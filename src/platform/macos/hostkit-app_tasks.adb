with Interfaces.C;
with Interfaces.C.Strings;
with System;

--  The Dock icon's menu: AppKit asks the application delegate for it
--  (-[NSApplicationDelegate applicationDockMenu:]) each time the menu
--  opens. The windowing library's delegate does not answer that, so Set
--  gives its class the method (class_addMethod), with an action of ours
--  that each item calls; the item's tag says which task it is, kept for
--  Take_Chosen. AppKit calls both on the main thread, inside the event
--  pump, as Take_Chosen is called.
--
--  The tasks come first, then a line and the recent places.
--
--  Each Objective-C message has an import of objc_msgSend with exactly its
--  own arguments and result, as Hostkit.Trash explains.
package body Hostkit.App_Tasks is

   package C renames Interfaces.C;

   use type System.Address;

   --  The tasks, then the recent places: an item's tag is its place here.
   Offered : Task_Vectors.Vector;
   --  How many of Offered are tasks; the recent places follow, after a line.
   Task_Count, Other_Start : Natural := 0;
   Chosen  : Natural := 0
     with Atomic;
   Added   : Boolean := False;

   function Objc_Get_Class (Name : C.char_array) return System.Address
     with Import, Convention => C, External_Name => "objc_getClass";

   function Object_Get_Class (Object : System.Address) return System.Address
     with Import, Convention => C, External_Name => "object_getClass";

   function Sel_Register_Name (Name : C.char_array) return System.Address
     with Import, Convention => C, External_Name => "sel_registerName";

   function Class_Add_Method
     (Class    : System.Address;
      Selector : System.Address;
      Method   : System.Address;
      Types    : C.char_array)
      return C.unsigned_char
     with Import, Convention => C, External_Name => "class_addMethod";

   --  [NSApplication sharedApplication], [app delegate], [NSMenu new],
   --  [NSMenuItem alloc], [object autorelease].
   function Send (Receiver : System.Address; Selector : System.Address) return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [object release], [menu addItem:], [item setTarget:].
   procedure Send_Object (Receiver : System.Address; Selector : System.Address; Object : System.Address)
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [NSString stringWithUTF8String:]
   function Send_C_String
     (Receiver : System.Address;
      Selector : System.Address;
      Text     : C.Strings.chars_ptr)
      return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [item initWithTitle:action:keyEquivalent:]
   function Send_Init_Item
     (Receiver : System.Address;
      Selector : System.Address;
      Title    : System.Address;
      Action   : System.Address;
      Key      : System.Address)
      return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [item setTag:]
   procedure Send_Long (Receiver : System.Address; Selector : System.Address; Value : C.long)
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [sender tag]
   function Send_Get_Long (Receiver : System.Address; Selector : System.Address) return C.long
     with Import, Convention => C, External_Name => "objc_msgSend";

   procedure Release (Object : System.Address);

   function Selector (Name : String) return System.Address is (Sel_Register_Name (C.To_C (Name)));

   function NS_String (Text : String) return System.Address is
      Chars  : C.Strings.chars_ptr := C.Strings.New_String (Text);
      Result : constant System.Address :=
        Send_C_String (Objc_Get_Class (C.To_C ("NSString")), Selector ("stringWithUTF8String:"), Chars);
   begin
      C.Strings.Free (Chars);
      return Result;
   end NS_String;

   procedure Release (Object : System.Address) is
   begin
      if Object /= System.Null_Address then
         Send_Object (Object, Selector ("release"), System.Null_Address);
      end if;
   end Release;

   --  -[delegate hostkitAppTask:]: an item chosen.
   procedure Task_Chosen (Self : System.Address; Command : System.Address; Sender : System.Address)
     with Convention => C;

   procedure Task_Chosen (Self : System.Address; Command : System.Address; Sender : System.Address) is
      pragma Unreferenced (Self, Command);
      Tag : C.long;
   begin
      if Sender /= System.Null_Address then
         Tag := Send_Get_Long (Sender, Selector ("tag"));
         if Tag in 1 .. C.long (Offered.Length) then
            Chosen := Natural (Tag);
         end if;
      end if;
   exception
      when others =>
         --  Nothing may leave a call from AppKit: the choice is lost.
         null;
   end Task_Chosen;

   --  -[delegate applicationDockMenu:]: a menu of the tasks, autoreleased.
   function Dock_Menu (Self : System.Address; Command : System.Address; Application : System.Address)
     return System.Address
     with Convention => C;

   function Dock_Menu (Self : System.Address; Command : System.Address; Application : System.Address)
     return System.Address
   is
      pragma Unreferenced (Command, Application);
      Menu : System.Address;
   begin
      if Offered.Is_Empty then
         return System.Null_Address;
      end if;
      Menu := Send (Objc_Get_Class (C.To_C ("NSMenu")), Selector ("new"));
      if Menu = System.Null_Address then
         return System.Null_Address;
      end if;
      for Index in Offered.First_Index .. Offered.Last_Index loop
         if Index > 1 and then (Index = Task_Count + 1 or else Index = Other_Start) then
            --  [NSMenuItem separatorItem]: a line between the tasks and the places.
            Send_Object (Menu, Selector ("addItem:"), Send (Objc_Get_Class (C.To_C ("NSMenuItem")),
                                                           Selector ("separatorItem")));
         end if;
         declare
            Item : constant System.Address :=
              Send_Init_Item
                (Send (Objc_Get_Class (C.To_C ("NSMenuItem")), Selector ("alloc")),
                 Selector ("initWithTitle:action:keyEquivalent:"),
                 NS_String (Ada.Strings.Unbounded.To_String (Offered (Index).Title)),
                 Selector ("hostkitAppTask:"),
                 NS_String (""));
         begin
            if Item /= System.Null_Address then
               Send_Object (Item, Selector ("setTarget:"), Self);
               Send_Long (Item, Selector ("setTag:"), C.long (Index));
               Send_Object (Menu, Selector ("addItem:"), Item);
               Release (Item);
            end if;
         end;
      end loop;
      return Send (Menu, Selector ("autorelease"));
   exception
      when others =>
         --  Nothing may leave a call from AppKit: no menu.
         return System.Null_Address;
   end Dock_Menu;

   procedure Set
     (Tasks        : Task_Vectors.Vector;
      Recent_Title : String := "";
      Recent       : Task_Vectors.Vector := Task_Vectors.Empty_Vector;
      Desktop_Id   : String := "")
   is
      Outcome : Publication;
   begin
      Publish (Outcome, Tasks, Recent_Title, Recent, "", Task_Vectors.Empty_Vector, Desktop_Id);
   end Set;

   procedure Publish
     (Result       : out Publication;
      Tasks        : Task_Vectors.Vector;
      Recent_Title : String;
      Recent       : Task_Vectors.Vector;
      Other_Title  : String;
      Other        : Task_Vectors.Vector;
      Desktop_Id   : String)
   is
      pragma Unreferenced (Recent_Title, Other_Title, Desktop_Id);
      use type C.unsigned_char;
      Application : System.Address;
      Delegate    : System.Address;
      Class       : System.Address;
      Ignored     : C.unsigned_char;
   begin
      Result := Refused;
      Offered := Tasks;
      Task_Count := Natural (Tasks.Length);
      Offered.Append (Recent);
      Other_Start := Offered.Last_Index + 1;
      Offered.Append (Other);
      Chosen := 0;
      if Added then
         Result := Published;
         return;
      end if;
      Application := Send (Objc_Get_Class (C.To_C ("NSApplication")), Selector ("sharedApplication"));
      Delegate := (if Application = System.Null_Address then System.Null_Address
                   else Send (Application, Selector ("delegate")));
      if Delegate = System.Null_Address then
         --  No delegate yet (the windowing library not up): a later Set adds them.
         return;
      end if;
      Class := Object_Get_Class (Delegate);
      --  "@@:@": an object back, from self, a selector and an object;
      --  "v@:@": nothing back. A method the class has already is kept.
      Ignored := Class_Add_Method (Class, Selector ("applicationDockMenu:"), Dock_Menu'Address, C.To_C ("@@:@"));
      if Ignored = 0 then
         return;
      end if;
      Ignored := Class_Add_Method (Class, Selector ("hostkitAppTask:"), Task_Chosen'Address, C.To_C ("v@:@"));
      if Ignored = 0 then
         return;
      end if;
      Added := True;
      Result := Published;
   exception
      when others =>
         --  The Dock keeps its plain menu.
         null;
   end Publish;

   procedure Take_Chosen (Found : out Boolean; Chosen : out App_Task) is
      Index : constant Natural := App_Tasks.Chosen;
   begin
      App_Tasks.Chosen := 0;
      Found := Index in Offered.First_Index .. Offered.Last_Index;
      Chosen := (if Found then Offered (Index) else (others => <>));
   end Take_Chosen;

end Hostkit.App_Tasks;
