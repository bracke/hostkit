with Ada.Calendar;
with Ada.Strings.Unbounded;
with Ada.Unchecked_Conversion;
with Interfaces.C;
with Interfaces.C.Strings;
with System.Storage_Elements;

--  AppKit's drag session, as Finder starts one: each path goes as a file
--  URL (an NSDraggingItem over an NSURL) with its icon, from the window's
--  content view, and a source object of ours answers which operations are
--  offered and hears how the drag ended. The session runs on the main
--  thread's event stream, so Start pumps that stream itself (as the window
--  library does, in the default run-loop mode) until the session ends.
--
--  The window is the GLFW window's NSWindow (glfwGetCocoaWindow, found in
--  the running program, so a program built without GLFW still links). The
--  source's class is made at run time (objc_allocateClassPair), once.
--
--  Each Objective-C message has an import of objc_msgSend with exactly its
--  own arguments and result, as Hostkit.Trash explains: on arm64 a variadic
--  call passes its arguments differently. NSPoint and NSRect go by value as
--  C structs of doubles, as AppKit takes them.
package body Hostkit.Drag_Out is

   package C renames Interfaces.C;

   use type System.Address;
   use type C.unsigned_long;
   use type C.unsigned_char;
   use type C.double;
   use type System.Storage_Elements.Integer_Address;
   use type Ada.Calendar.Time;

   type NS_Point is record
      X, Y : C.double := 0.0;
   end record
     with Convention => C_Pass_By_Copy;

   type NS_Rect is record
      X, Y, Width, Height : C.double := 0.0;
   end record
     with Convention => C_Pass_By_Copy;

   --  AppKit's numbers.
   Left_Mouse_Down    : constant C.unsigned_long := 1;
   Left_Mouse_Dragged : constant C.unsigned_long := 6;
   Operation_Copy     : constant C.unsigned_long := 1;
   Operation_Generic  : constant C.unsigned_long := 4;
   Operation_Move     : constant C.unsigned_long := 16;
   Any_Event          : constant C.unsigned_long := C.unsigned_long'Last;
   --  YES, as a BOOL.
   Yes : constant C.unsigned_char := 1;

   --  dlsym's RTLD_DEFAULT on Darwin, (void *) -2: every image the program has loaded.
   RTLD_Default : constant System.Address :=
     System.Storage_Elements.To_Address (System.Storage_Elements.Integer_Address'Last - 1);

   Icon_Size : constant C.double := 32.0;
   --  The longest a drag is waited for: nobody holds a button this long.
   Longest_Drag : constant Duration := 600.0;

   --  Set by the source object's methods while a session runs.
   Offered_Mask : C.unsigned_long := Operation_Copy;
   Ended        : Boolean := False;
   Ended_With   : C.unsigned_long := 0;
   --  The source object, made with its class on the first drag.
   Source : System.Address := System.Null_Address;

   function dlsym (Handle : System.Address; Name : C.Strings.chars_ptr) return System.Address
     with Import, Convention => C, External_Name => "dlsym";

   function Objc_Get_Class (Name : C.char_array) return System.Address
     with Import, Convention => C, External_Name => "objc_getClass";

   function Objc_Get_Protocol (Name : C.char_array) return System.Address
     with Import, Convention => C, External_Name => "objc_getProtocol";

   function Sel_Register_Name (Name : C.char_array) return System.Address
     with Import, Convention => C, External_Name => "sel_registerName";

   function Objc_Allocate_Class_Pair
     (Superclass : System.Address; Name : C.char_array; Extra_Bytes : C.size_t) return System.Address
     with Import, Convention => C, External_Name => "objc_allocateClassPair";

   procedure Objc_Register_Class_Pair (Class : System.Address)
     with Import, Convention => C, External_Name => "objc_registerClassPair";

   function Class_Add_Method
     (Class : System.Address; Selector : System.Address; Method : System.Address; Types : C.char_array)
      return C.unsigned_char
     with Import, Convention => C, External_Name => "class_addMethod";

   function Class_Add_Protocol (Class : System.Address; Protocol : System.Address) return C.unsigned_char
     with Import, Convention => C, External_Name => "class_addProtocol";

   function Autorelease_Pool_Push return System.Address
     with Import, Convention => C, External_Name => "objc_autoreleasePoolPush";

   procedure Autorelease_Pool_Pop (Pool : System.Address)
     with Import, Convention => C, External_Name => "objc_autoreleasePoolPop";

   --  glfwGetCocoaWindow
   type Cocoa_Window_Of is access function (Window : System.Address) return System.Address
     with Convention => C;

   --  [NSApplication sharedApplication], [app currentEvent], [window contentView],
   --  [NSMutableArray array], [NSWorkspace sharedWorkspace], [Class alloc],
   --  [object init], [object autorelease], [event window], [NSProcessInfo processInfo].
   function Send (Receiver : System.Address; Selector : System.Address) return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [event type], [NSEvent modifierFlags], [array count]
   function Send_Unsigned (Receiver : System.Address; Selector : System.Address) return C.unsigned_long
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [window windowNumber]
   function Send_Long (Receiver : System.Address; Selector : System.Address) return C.long
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [processInfo systemUptime]
   function Send_Double (Receiver : System.Address; Selector : System.Address) return C.double
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [window mouseLocationOutsideOfEventStream]
   function Send_Point (Receiver : System.Address; Selector : System.Address) return NS_Point
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [view convertPoint:fromView:]
   function Send_Convert
     (Receiver : System.Address; Selector : System.Address; Point : NS_Point; From : System.Address)
      return NS_Point
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [NSString stringWithUTF8String:]
   function Send_C_String (Receiver : System.Address; Selector : System.Address; Text : C.Strings.chars_ptr)
     return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [NSURL fileURLWithPath:], [workspace iconForFile:], [item initWithPasteboardWriter:]
   function Send_Object (Receiver : System.Address; Selector : System.Address; Object : System.Address)
     return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [array addObject:], [app sendEvent:]
   procedure Send_Object (Receiver : System.Address; Selector : System.Address; Object : System.Address)
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [session setAnimatesToStartingPositionOnCancelOrFail:]
   procedure Send_Bool (Receiver : System.Address; Selector : System.Address; Value : C.unsigned_char)
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [item setDraggingFrame:contents:]
   procedure Send_Frame
     (Receiver : System.Address; Selector : System.Address; Frame : NS_Rect; Contents : System.Address)
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [view beginDraggingSessionWithItems:event:source:]
   function Send_Begin
     (Receiver : System.Address;
      Selector : System.Address;
      Items    : System.Address;
      Event    : System.Address;
      Source   : System.Address)
      return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [NSDate dateWithTimeIntervalSinceNow:]
   function Send_Interval (Receiver : System.Address; Selector : System.Address; Seconds : C.double)
     return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [app nextEventMatchingMask:untilDate:inMode:dequeue:]
   function Send_Next_Event
     (Receiver   : System.Address;
      Selector   : System.Address;
      Mask       : C.unsigned_long;
      Until_Date : System.Address;
      Mode       : System.Address;
      Dequeue    : C.unsigned_char)
      return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [NSEvent mouseEventWithType:location:modifierFlags:timestamp:windowNumber:context:
   --   eventNumber:clickCount:pressure:]
   function Send_Mouse_Event
     (Receiver     : System.Address;
      Selector     : System.Address;
      Kind         : C.unsigned_long;
      Location     : NS_Point;
      Flags        : C.unsigned_long;
      Timestamp    : C.double;
      Window       : C.long;
      Context      : System.Address;
      Event_Number : C.long;
      Click_Count  : C.long;
      Pressure     : C.C_float)
      return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   function Selector (Name : String) return System.Address is (Sel_Register_Name (C.To_C (Name)));

   function Class_Named (Name : String) return System.Address is (Objc_Get_Class (C.To_C (Name)));

   function NS_String (Text : String) return System.Address is
      Chars  : C.Strings.chars_ptr := C.Strings.New_String (Text);
      Result : constant System.Address :=
        Send_C_String (Class_Named ("NSString"), Selector ("stringWithUTF8String:"), Chars);
   begin
      C.Strings.Free (Chars);
      return Result;
   end NS_String;

   function Cocoa_Window (Glfw_Window : System.Address) return System.Address is
      function To_Function is new Ada.Unchecked_Conversion (System.Address, Cocoa_Window_Of);
      Name  : C.Strings.chars_ptr := C.Strings.New_String ("glfwGetCocoaWindow");
      Found : constant System.Address := dlsym (RTLD_Default, Name);
   begin
      C.Strings.Free (Name);
      if Found = System.Null_Address or else Glfw_Window = System.Null_Address then
         return System.Null_Address;
      end if;
      return To_Function (Found) (Glfw_Window);
   end Cocoa_Window;

   --  -[source draggingSession:sourceOperationMaskForDraggingContext:]
   function Operation_Mask (Self, Command, Session : System.Address; Context : C.long) return C.unsigned_long
     with Convention => C;

   function Operation_Mask (Self, Command, Session : System.Address; Context : C.long) return C.unsigned_long is
      pragma Unreferenced (Self, Command, Session, Context);
   begin
      return Offered_Mask;
   end Operation_Mask;

   --  -[source draggingSession:endedAtPoint:operation:]
   procedure Session_Ended
     (Self, Command, Session : System.Address; Screen_Point : NS_Point; Operation : C.unsigned_long)
     with Convention => C;

   procedure Session_Ended
     (Self, Command, Session : System.Address; Screen_Point : NS_Point; Operation : C.unsigned_long)
   is
      pragma Unreferenced (Self, Command, Session, Screen_Point);
   begin
      Ended_With := Operation;
      Ended := True;
   end Session_Ended;

   --  The source object, its class made and registered on the first call.
   function Drag_Source return System.Address is
      Class : System.Address;
   begin
      if Source /= System.Null_Address then
         return Source;
      end if;
      Class := Class_Named ("HostkitDragOutSource");
      if Class = System.Null_Address then
         Class := Objc_Allocate_Class_Pair (Class_Named ("NSObject"), C.To_C ("HostkitDragOutSource"), 0);
         if Class = System.Null_Address then
            return System.Null_Address;
         end if;
         if Class_Add_Method (Class, Selector ("draggingSession:sourceOperationMaskForDraggingContext:"),
                              Operation_Mask'Address, C.To_C ("Q@:@q")) = 0
           or else Class_Add_Method (Class, Selector ("draggingSession:endedAtPoint:operation:"),
                                     Session_Ended'Address, C.To_C ("v@:@{CGPoint=dd}Q")) = 0
         then
            return System.Null_Address;
         end if;
         declare
            Protocol : constant System.Address := Objc_Get_Protocol (C.To_C ("NSDraggingSource"));
            Added    : C.unsigned_char;
         begin
            if Protocol /= System.Null_Address then
               Added := Class_Add_Protocol (Class, Protocol);
               pragma Unreferenced (Added);
            end if;
         end;
         Objc_Register_Class_Pair (Class);
      end if;
      Source := Send (Send (Class, Selector ("alloc")), Selector ("init"));
      return Source;
   end Drag_Source;

   function Available return Boolean is
     (Class_Named ("NSDraggingItem") /= System.Null_Address
      and then Class_Named ("NSApplication") /= System.Null_Address);

   --  The event the session starts from: the pressed button's latest event
   --  in Window, or one made at the pointer when the latest is another kind.
   function Starting_Event (Application, Window : System.Address) return System.Address is
      Latest : constant System.Address := Send (Application, Selector ("currentEvent"));
   begin
      if Latest /= System.Null_Address
        and then Send_Unsigned (Latest, Selector ("type")) in Left_Mouse_Down | Left_Mouse_Dragged
        and then Send (Latest, Selector ("window")) = Window
      then
         return Latest;
      end if;
      return Send_Mouse_Event
        (Class_Named ("NSEvent"),
         Selector ("mouseEventWithType:location:modifierFlags:timestamp:windowNumber:"
                   & "context:eventNumber:clickCount:pressure:"),
         Kind         => Left_Mouse_Dragged,
         Location     => Send_Point (Window, Selector ("mouseLocationOutsideOfEventStream")),
         Flags        => Send_Unsigned (Class_Named ("NSEvent"), Selector ("modifierFlags")),
         Timestamp    => Send_Double (Send (Class_Named ("NSProcessInfo"), Selector ("processInfo")),
                                      Selector ("systemUptime")),
         Window       => Send_Long (Window, Selector ("windowNumber")),
         Context      => System.Null_Address,
         Event_Number => 0,
         Click_Count  => 1,
         Pressure     => 1.0);
   end Starting_Event;

   --  The dragging items for Paths, each a file URL with its icon, fanned
   --  out a little from At_Pointer (in View's coordinates).
   function Items_For (Paths : String_Vectors.Vector; At_Pointer : NS_Point) return System.Address is
      Items     : constant System.Address := Send (Class_Named ("NSMutableArray"), Selector ("array"));
      Workspace : constant System.Address := Send (Class_Named ("NSWorkspace"), Selector ("sharedWorkspace"));
      Offset    : C.double := 0.0;
   begin
      if Items = System.Null_Address then
         return System.Null_Address;
      end if;
      for Path of Paths loop
         declare
            Text : constant System.Address := NS_String (Ada.Strings.Unbounded.To_String (Path));
            URL  : constant System.Address :=
              (if Text = System.Null_Address then System.Null_Address
               else Send_Object (Class_Named ("NSURL"), Selector ("fileURLWithPath:"), Text));
            Item : System.Address := System.Null_Address;
         begin
            if URL /= System.Null_Address then
               Item := Send_Object (Send (Class_Named ("NSDraggingItem"), Selector ("alloc")),
                                    Selector ("initWithPasteboardWriter:"), URL);
            end if;
            if Item /= System.Null_Address then
               Item := Send (Item, Selector ("autorelease"));
               Send_Frame (Item, Selector ("setDraggingFrame:contents:"),
                           (X      => At_Pointer.X - Icon_Size / 2.0 + Offset,
                            Y      => At_Pointer.Y - Icon_Size / 2.0 - Offset,
                            Width  => Icon_Size,
                            Height => Icon_Size),
                           (if Workspace = System.Null_Address then System.Null_Address
                            else Send_Object (Workspace, Selector ("iconForFile:"), Text)));
               Send_Object (Items, Selector ("addObject:"), Item);
               Offset := Offset + 4.0;
            end if;
         end;
      end loop;
      return Items;
   end Items_For;

   --  Hand the main thread's events to AppKit until the session has ended.
   procedure Pump_Until_Ended (Application : System.Address) is
      Mode  : constant System.Address := NS_String ("kCFRunLoopDefaultMode");
      Began : constant Ada.Calendar.Time := Ada.Calendar.Clock;
   begin
      while not Ended and then Ada.Calendar.Clock - Began < Longest_Drag loop
         declare
            Inner : constant System.Address := Autorelease_Pool_Push;
            Next  : constant System.Address :=
              Send_Next_Event
                (Application, Selector ("nextEventMatchingMask:untilDate:inMode:dequeue:"), Any_Event,
                 Send_Interval (Class_Named ("NSDate"), Selector ("dateWithTimeIntervalSinceNow:"), 0.05),
                 Mode, Yes);
         begin
            if Next /= System.Null_Address then
               Send_Object (Application, Selector ("sendEvent:"), Next);
            end if;
            Autorelease_Pool_Pop (Inner);
         end;
      end loop;
   end Pump_Until_Ended;

   function Start (Glfw_Window : System.Address; Paths : String_Vectors.Vector; Allow_Move : Boolean) return Outcome is
      Window : constant System.Address := Cocoa_Window (Glfw_Window);
      Pool   : System.Address;
      Result : Outcome := Not_Started;
   begin
      if Window = System.Null_Address or else Paths.Is_Empty or else not Available then
         return Not_Started;
      end if;
      Pool := Autorelease_Pool_Push;
      declare
         Application   : constant System.Address :=
           Send (Class_Named ("NSApplication"), Selector ("sharedApplication"));
         View          : constant System.Address := Send (Window, Selector ("contentView"));
         Source_Object : constant System.Address := Drag_Source;
         Event         : System.Address := System.Null_Address;
         Items         : System.Address := System.Null_Address;
         Session       : System.Address := System.Null_Address;
      begin
         if Application /= System.Null_Address and then View /= System.Null_Address
           and then Source_Object /= System.Null_Address
         then
            Event := Starting_Event (Application, Window);
         end if;
         if Event /= System.Null_Address then
            Items := Items_For
              (Paths, Send_Convert (View, Selector ("convertPoint:fromView:"),
                                    Send_Point (Window, Selector ("mouseLocationOutsideOfEventStream")),
                                    System.Null_Address));
         end if;
         if Items /= System.Null_Address and then Send_Unsigned (Items, Selector ("count")) > 0 then
            --  Finder's offer: a copy, or a move where the receiver sees fit.
            Offered_Mask := (if Allow_Move then Operation_Copy or Operation_Generic or Operation_Move
                             else Operation_Copy);
            Ended := False;
            Ended_With := 0;
            Session := Send_Begin (View, Selector ("beginDraggingSessionWithItems:event:source:"),
                                   Items, Event, Source_Object);
         end if;
         if Session /= System.Null_Address then
            Send_Bool (Session, Selector ("setAnimatesToStartingPositionOnCancelOrFail:"), Yes);
            Pump_Until_Ended (Application);
            Result :=
              (if not Ended or else Ended_With = 0 then Cancelled
               elsif (Ended_With and (Operation_Move or Operation_Generic)) /= 0 then Moved
               else Copied);
         end if;
      end;
      Autorelease_Pool_Pop (Pool);
      return Result;
   end Start;

end Hostkit.Drag_Out;
