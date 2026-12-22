with Ada.Calendar;
with Ada.Environment_Variables;
with Ada.Strings.Unbounded;
with Ada.Unchecked_Conversion;
with Interfaces;
with Interfaces.C;
with Interfaces.C.Strings;

--  The X11 drag protocol (XDND, version 5) as the drag's source, on an X
--  connection of its own: libX11 is loaded when a drag starts, so a program
--  that never drags (or runs with no display) does not need it. The window
--  library's connection gives up the pointer the press grabbed; this one
--  grabs it, finds the window under it that takes drops, and talks to it
--  until the drop is done. The files go as a text/uri-list.
package body Hostkit.Drag_Out is

   package C renames Interfaces.C;
   use Ada.Strings.Unbounded;
   use Interfaces;
   use type System.Address;
   use type C.int;
   use type C.unsigned_long;
   use type C.unsigned;
   use type System.Bit_Order;

   subtype X_Id is C.unsigned_long;
   None : constant X_Id := 0;

   --  An XEvent: 24 longs. Read and written by word, which holds on the
   --  64-bit little-endian hosts Available allows.
   type Words is array (0 .. 23) of Unsigned_64 with Convention => C;
   type X_Event is record
      Data : Words := [others => 0];
   end record
     with Convention => C;

   --  X's numbers.
   Key_Press_Event       : constant := 2;
   Button_Release_Event  : constant := 5;
   Motion_Event          : constant := 6;
   Selection_Request     : constant := 30;
   Selection_Notify      : constant := 31;
   Client_Message        : constant := 33;
   Key_Press_Mask        : constant := 1;
   Button_Press_Mask     : constant := 4;
   Button_Release_Mask   : constant := 8;
   Pointer_Motion_Mask   : constant := 64;
   Grab_Async            : constant := 1;
   Grab_Success          : constant := 0;
   Shift_Mask            : constant := 1;
   Escape_Keysym         : constant := 16#FF1B#;
   Atom_Type             : constant X_Id := 4;
   Replace_Mode          : constant := 0;
   Hand_Cursor           : constant := 60;
   No_Drop_Cursor        : constant := 24;
   Version               : constant := 5;

   RTLD_NOW : constant C.int := 2;

   function dlopen (Name : C.Strings.chars_ptr; Flags : C.int) return System.Address
     with Import, Convention => C, External_Name => "dlopen";

   function dlsym (Handle : System.Address; Name : C.Strings.chars_ptr) return System.Address
     with Import, Convention => C, External_Name => "dlsym";

   type Open_Display_Function is access function (Name : C.Strings.chars_ptr) return System.Address
     with Convention => C;
   type Close_Display_Function is access function (Display : System.Address) return C.int
     with Convention => C;
   type Root_Function is access function (Display : System.Address) return X_Id
     with Convention => C;
   type Create_Window_Function is access function
     (Display : System.Address; Parent : X_Id; X, Y : C.int; Width, Height, Border_Width : C.unsigned;
      Border, Background : C.unsigned_long) return X_Id
     with Convention => C;
   type Destroy_Window_Function is access function (Display : System.Address; Window : X_Id) return C.int
     with Convention => C;
   type Intern_Atom_Function is access function
     (Display : System.Address; Name : C.Strings.chars_ptr; Only_If_Exists : C.int) return X_Id
     with Convention => C;
   type Set_Owner_Function is access function
     (Display : System.Address; Selection, Owner, Time : X_Id) return C.int
     with Convention => C;
   type Grab_Pointer_Function is access function
     (Display : System.Address; Window : X_Id; Owner_Events : C.int; Mask : C.unsigned;
      Pointer_Mode, Keyboard_Mode : C.int; Confine_To, Cursor, Time : X_Id) return C.int
     with Convention => C;
   type Ungrab_Function is access function (Display : System.Address; Time : X_Id) return C.int
     with Convention => C;
   type Grab_Keyboard_Function is access function
     (Display : System.Address; Window : X_Id; Owner_Events : C.int; Pointer_Mode, Keyboard_Mode : C.int;
      Time : X_Id) return C.int
     with Convention => C;
   type Change_Grab_Function is access function
     (Display : System.Address; Mask : C.unsigned; Cursor, Time : X_Id) return C.int
     with Convention => C;
   type Query_Pointer_Function is access function
     (Display : System.Address; Window : X_Id; Root, Child : access X_Id; Root_X, Root_Y, Win_X, Win_Y : access C.int;
      Mask : access C.unsigned) return C.int
     with Convention => C;
   type Translate_Function is access function
     (Display : System.Address; Source, Target : X_Id; Source_X, Source_Y : C.int; Target_X, Target_Y : access C.int;
      Child : access X_Id) return C.int
     with Convention => C;
   type Get_Property_Function is access function
     (Display : System.Address; Window, Property : X_Id; Offset, Length : C.long; Delete : C.int; Wanted : X_Id;
      Actual_Type : access X_Id; Actual_Format : access C.int; Count, After : access C.unsigned_long;
      Data : access System.Address) return C.int
     with Convention => C;
   type Change_Property_Function is access function
     (Display : System.Address; Window, Property, Kind : X_Id; Format, Mode : C.int; Data : System.Address;
      Count : C.int) return C.int
     with Convention => C;
   type Free_Function is access function (Data : System.Address) return C.int
     with Convention => C;
   type Send_Event_Function is access function
     (Display : System.Address; Window : X_Id; Propagate : C.int; Mask : C.long; Event : access X_Event) return C.int
     with Convention => C;
   type Pending_Function is access function (Display : System.Address) return C.int
     with Convention => C;
   type Next_Event_Function is access function (Display : System.Address; Event : access X_Event) return C.int
     with Convention => C;
   type Flush_Function is access function (Display : System.Address) return C.int
     with Convention => C;
   type Font_Cursor_Function is access function (Display : System.Address; Shape : C.unsigned) return X_Id
     with Convention => C;
   type Free_Cursor_Function is access function (Display : System.Address; Cursor : X_Id) return C.int
     with Convention => C;
   type Keycode_Function is access function (Display : System.Address; Keysym : X_Id) return C.unsigned_char
     with Convention => C;
   type Glfw_Display_Function is access function return System.Address
     with Convention => C;
   type Glfw_Window_Function is access function (Window : System.Address) return X_Id
     with Convention => C;

   function Symbol (Handle : System.Address; Name : String) return System.Address is
      Text   : C.Strings.chars_ptr := C.Strings.New_String (Name);
      Result : constant System.Address := dlsym (Handle, Text);
   begin
      C.Strings.Free (Text);
      return Result;
   end Symbol;

   function Load_X11 return System.Address is
      Text   : C.Strings.chars_ptr := C.Strings.New_String ("libX11.so.6");
      Result : constant System.Address := dlopen (Text, RTLD_NOW);
   begin
      C.Strings.Free (Text);
      return Result;
   end Load_X11;

   --  The program's own symbols (dlsym's RTLD_DEFAULT): the window library's.
   Program : constant System.Address := System.Null_Address;

   function Available return Boolean is
     (Standard'Address_Size = 64
      and then System.Default_Bit_Order = System.Low_Order_First
      and then Ada.Environment_Variables.Exists ("DISPLAY")
      and then Ada.Environment_Variables.Value ("DISPLAY") /= ""
      and then Symbol (Program, "glfwGetX11Display") /= System.Null_Address
      and then Symbol (Program, "glfwGetX11Window") /= System.Null_Address
      and then Load_X11 /= System.Null_Address);

   --  Paths as a text/uri-list: file URIs, the bytes outside the unreserved
   --  set and "/" percent-encoded, each line ended by CR LF.
   function Uri_List (Paths : String_Vectors.Vector) return String is
      Hex  : constant String := "0123456789ABCDEF";
      Text : Unbounded_String;
   begin
      for Path of Paths loop
         Append (Text, "file://");
         for Char of To_String (Path) loop
            if Char in 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '-' | '.' | '_' | '~' | '/' then
               Append (Text, Char);
            else
               Append (Text, '%');
               Append (Text, Hex (Character'Pos (Char) / 16 + 1));
               Append (Text, Hex (Character'Pos (Char) mod 16 + 1));
            end if;
         end loop;
         Append (Text, ASCII.CR & ASCII.LF);
      end loop;
      return To_String (Text);
   end Uri_List;

   function Start (Glfw_Window : System.Address; Paths : String_Vectors.Vector; Allow_Move : Boolean) return Outcome is
      Library : System.Address;
   begin
      if Paths.Is_Empty or else not Available then
         return Not_Started;
      end if;
      Library := Load_X11;
      declare
         generic
            type Subprogram is private;
         function Get (Name : String) return Subprogram;

         function Get (Name : String) return Subprogram is
            function Convert is new Ada.Unchecked_Conversion (System.Address, Subprogram);
         begin
            return Convert (Symbol (Library, Name));
         end Get;

         function Get_Open is new Get (Open_Display_Function);
         function Get_Close is new Get (Close_Display_Function);
         function Get_Root is new Get (Root_Function);
         function Get_Create is new Get (Create_Window_Function);
         function Get_Destroy is new Get (Destroy_Window_Function);
         function Get_Intern is new Get (Intern_Atom_Function);
         function Get_Owner is new Get (Set_Owner_Function);
         function Get_Grab is new Get (Grab_Pointer_Function);
         function Get_Ungrab is new Get (Ungrab_Function);
         function Get_Grab_Keyboard is new Get (Grab_Keyboard_Function);
         function Get_Change_Grab is new Get (Change_Grab_Function);
         function Get_Query is new Get (Query_Pointer_Function);
         function Get_Translate is new Get (Translate_Function);
         function Get_Get_Property is new Get (Get_Property_Function);
         function Get_Change_Property is new Get (Change_Property_Function);
         function Get_Free is new Get (Free_Function);
         function Get_Send is new Get (Send_Event_Function);
         function Get_Pending is new Get (Pending_Function);
         function Get_Next is new Get (Next_Event_Function);
         function Get_Flush is new Get (Flush_Function);
         function Get_Font_Cursor is new Get (Font_Cursor_Function);
         function Get_Free_Cursor is new Get (Free_Cursor_Function);
         function Get_Keycode is new Get (Keycode_Function);

         function To_Glfw_Display is new Ada.Unchecked_Conversion (System.Address, Glfw_Display_Function);
         function To_Glfw_Window is new Ada.Unchecked_Conversion (System.Address, Glfw_Window_Function);

         X_Open_Display       : constant Open_Display_Function := Get_Open ("XOpenDisplay");
         X_Close_Display      : constant Close_Display_Function := Get_Close ("XCloseDisplay");
         X_Root               : constant Root_Function := Get_Root ("XDefaultRootWindow");
         X_Create_Window      : constant Create_Window_Function := Get_Create ("XCreateSimpleWindow");
         X_Destroy_Window     : constant Destroy_Window_Function := Get_Destroy ("XDestroyWindow");
         X_Intern_Atom        : constant Intern_Atom_Function := Get_Intern ("XInternAtom");
         X_Set_Owner          : constant Set_Owner_Function := Get_Owner ("XSetSelectionOwner");
         X_Grab_Pointer       : constant Grab_Pointer_Function := Get_Grab ("XGrabPointer");
         X_Ungrab_Pointer     : constant Ungrab_Function := Get_Ungrab ("XUngrabPointer");
         X_Grab_Keyboard      : constant Grab_Keyboard_Function := Get_Grab_Keyboard ("XGrabKeyboard");
         X_Ungrab_Keyboard    : constant Ungrab_Function := Get_Ungrab ("XUngrabKeyboard");
         X_Change_Grab        : constant Change_Grab_Function := Get_Change_Grab ("XChangeActivePointerGrab");
         X_Query_Pointer      : constant Query_Pointer_Function := Get_Query ("XQueryPointer");
         X_Translate          : constant Translate_Function := Get_Translate ("XTranslateCoordinates");
         X_Get_Property       : constant Get_Property_Function := Get_Get_Property ("XGetWindowProperty");
         X_Change_Property    : constant Change_Property_Function := Get_Change_Property ("XChangeProperty");
         X_Free               : constant Free_Function := Get_Free ("XFree");
         X_Send_Event         : constant Send_Event_Function := Get_Send ("XSendEvent");
         X_Pending            : constant Pending_Function := Get_Pending ("XPending");
         X_Next_Event         : constant Next_Event_Function := Get_Next ("XNextEvent");
         X_Flush              : constant Flush_Function := Get_Flush ("XFlush");
         X_Font_Cursor        : constant Font_Cursor_Function := Get_Font_Cursor ("XCreateFontCursor");
         X_Free_Cursor        : constant Free_Cursor_Function := Get_Free_Cursor ("XFreeCursor");
         X_Keycode            : constant Keycode_Function := Get_Keycode ("XKeysymToKeycode");
         Glfw_Display         : constant Glfw_Display_Function :=
           To_Glfw_Display (Symbol (Program, "glfwGetX11Display"));
         Glfw_Window_Of       : constant Glfw_Window_Function :=
           To_Glfw_Window (Symbol (Program, "glfwGetX11Window"));
      begin
         if X_Open_Display = null or else X_Close_Display = null or else X_Root = null
           or else X_Create_Window = null or else X_Destroy_Window = null or else X_Intern_Atom = null
           or else X_Set_Owner = null or else X_Grab_Pointer = null or else X_Ungrab_Pointer = null
           or else X_Grab_Keyboard = null or else X_Ungrab_Keyboard = null or else X_Change_Grab = null
           or else X_Query_Pointer = null or else X_Translate = null or else X_Get_Property = null
           or else X_Change_Property = null or else X_Free = null or else X_Send_Event = null
           or else X_Pending = null or else X_Next_Event = null or else X_Flush = null
           or else X_Font_Cursor = null or else X_Free_Cursor = null or else X_Keycode = null
           or else Glfw_Display = null or else Glfw_Window_Of = null
         then
            return Not_Started;
         end if;
         declare
            Own_Display : constant System.Address := Glfw_Display.all;
            Own_Window  : constant X_Id := Glfw_Window_Of (Glfw_Window);
            Display     : constant System.Address := X_Open_Display (C.Strings.Null_Ptr);
         begin
            if Display = System.Null_Address or else Own_Display = System.Null_Address then
               if Display /= System.Null_Address then
                  declare
                     Ignored : constant C.int := X_Close_Display (Display);
                     pragma Unreferenced (Ignored);
                  begin
                     null;
                  end;
               end if;
               return Not_Started;
            end if;
            declare
               function Atom (Name : String) return X_Id is
                  Text   : C.Strings.chars_ptr := C.Strings.New_String (Name);
                  Result : constant X_Id := X_Intern_Atom (Display, Text, 0);
               begin
                  C.Strings.Free (Text);
                  return Result;
               end Atom;

               Root         : constant X_Id := X_Root (Display);
               Source       : constant X_Id := X_Create_Window (Display, Root, -10, -10, 1, 1, 0, 0, 0);
               Aware        : constant X_Id := Atom ("XdndAware");
               Proxy_Atom   : constant X_Id := Atom ("XdndProxy");
               Selection    : constant X_Id := Atom ("XdndSelection");
               Enter        : constant X_Id := Atom ("XdndEnter");
               Position     : constant X_Id := Atom ("XdndPosition");
               Status       : constant X_Id := Atom ("XdndStatus");
               Leave        : constant X_Id := Atom ("XdndLeave");
               Drop         : constant X_Id := Atom ("XdndDrop");
               Finished     : constant X_Id := Atom ("XdndFinished");
               Copy_Action  : constant X_Id := Atom ("XdndActionCopy");
               Move_Action  : constant X_Id := Atom ("XdndActionMove");
               Uri_Type     : constant X_Id := Atom ("text/uri-list");
               Targets_Atom : constant X_Id := Atom ("TARGETS");
               Delete_Atom  : constant X_Id := Atom ("DELETE");
               Null_Atom    : constant X_Id := Atom ("NULL");
               Uris         : constant String := Uri_List (Paths);
               Uri_Bytes    : aliased C.char_array := C.To_C (Uris, Append_Nul => True);
               Escape_Code  : constant C.unsigned_char := X_Keycode (Display, Escape_Keysym);
               Hand         : constant X_Id := X_Font_Cursor (Display, Hand_Cursor);
               No_Drop      : constant X_Id := X_Font_Cursor (Display, No_Drop_Cursor);

               Target          : X_Id := None;
               Target_Proxy    : X_Id := None;
               Target_Version  : Natural := 0;
               Accepted        : Boolean := False;
               Accepted_Action : X_Id := None;
               Awaiting_Status : Boolean := False;
               Position_Owed   : Boolean := False;
               Pointer_X       : C.int := 0;
               Pointer_Y       : C.int := 0;
               Time            : X_Id := 0;
               Shifted         : Boolean := False;
               Result          : Outcome := Cancelled;
               Ignored         : C.int;

               function Low (Word : Unsigned_64) return Unsigned_32 is (Unsigned_32 (Word and 16#FFFF_FFFF#));
               function High (Word : Unsigned_64) return Unsigned_32 is (Unsigned_32 (Shift_Right (Word, 32)));
               function Signed (Value : Unsigned_32) return C.int is
                 (if Value >= 16#8000_0000# then C.int (Long_Long_Integer (Value) - 2 ** 32) else C.int (Value));

               --  A window's value for a property of atoms or windows, None when it has none.
               function Property_Of (Window, Property : X_Id; Kind : X_Id) return X_Id is
                  Actual : aliased X_Id := None;
                  Format : aliased C.int := 0;
                  Count  : aliased C.unsigned_long := 0;
                  After  : aliased C.unsigned_long := 0;
                  Data   : aliased System.Address := System.Null_Address;
                  Value  : X_Id := None;
               begin
                  if X_Get_Property
                       (Display, Window, Property, 0, 1, 0, Kind, Actual'Access, Format'Access, Count'Access,
                        After'Access, Data'Access) = 0
                    and then Data /= System.Null_Address
                  then
                     if Count >= 1 and then Format = 32 then
                        declare
                           Item : X_Id with Import, Address => Data;
                        begin
                           Value := Item;
                        end;
                     end if;
                     Ignored := X_Free (Data);
                  end if;
                  return Value;
               end Property_Of;

               --  The deepest window under the point that takes drops, None when none does.
               procedure Find_Target (X, Y : C.int; Found, Proxy : out X_Id; Found_Version : out Natural) is
                  Window : X_Id := Root;
                  Child  : aliased X_Id;
                  Into_X : aliased C.int;
                  Into_Y : aliased C.int;
               begin
                  Found := None;
                  Proxy := None;
                  Found_Version := 0;
                  loop
                     Child := None;
                     exit when X_Translate (Display, Root, Window, X, Y, Into_X'Access, Into_Y'Access, Child'Access) = 0
                       or else Child = None;
                     Window := Child;
                     declare
                        Level : constant X_Id := Property_Of (Window, Aware, Atom_Type);
                     begin
                        if Level >= 3 then
                           Found := Window;
                           Found_Version := Natural'Min (Version, Natural (Level));
                           declare
                              Via : constant X_Id := Property_Of (Window, Proxy_Atom, 33);
                           begin
                              Proxy := Via;
                           end;
                           exit;
                        end if;
                     end;
                  end loop;
                  --  This program's own window takes its drops itself.
                  if Found = Own_Window then
                     Found := None;
                     Proxy := None;
                     Found_Version := 0;
                  end if;
               end Find_Target;

               procedure Send (Message : X_Id; L0, L1, L2, L3, L4 : X_Id) is
                  Event : aliased X_Event;
                  Into  : constant X_Id := (if Target_Proxy /= None then Target_Proxy else Target);
               begin
                  Event.Data (0) := Client_Message;
                  Event.Data (2) := 1;
                  Event.Data (4) := Unsigned_64 (Target);
                  Event.Data (5) := Unsigned_64 (Message);
                  Event.Data (6) := 32;
                  Event.Data (7) := Unsigned_64 (L0);
                  Event.Data (8) := Unsigned_64 (L1);
                  Event.Data (9) := Unsigned_64 (L2);
                  Event.Data (10) := Unsigned_64 (L3);
                  Event.Data (11) := Unsigned_64 (L4);
                  Ignored := X_Send_Event (Display, Into, 0, 0, Event'Access);
                  Ignored := X_Flush (Display);
               end Send;

               function Wanted_Action return X_Id is
                 (if Shifted and then Allow_Move then Move_Action else Copy_Action);

               procedure Send_Position is
               begin
                  if Target = None then
                     return;
                  end if;
                  if Awaiting_Status then
                     Position_Owed := True;
                     return;
                  end if;
                  Send (Position, Source, 0,
                        X_Id (Shift_Left (Unsigned_64 (Unsigned_32 (Pointer_X) and 16#FFFF#), 16)
                              or Unsigned_64 (Unsigned_32 (Pointer_Y) and 16#FFFF#)),
                        Time, Wanted_Action);
                  Awaiting_Status := True;
               end Send_Position;

               procedure Show_Cursor is
               begin
                  Ignored :=
                    X_Change_Grab
                      (Display, Button_Press_Mask + Button_Release_Mask + Pointer_Motion_Mask,
                       (if Accepted then Hand else No_Drop), Time);
               end Show_Cursor;

               procedure Moved_To (X, Y : C.int) is
                  Found         : X_Id;
                  Proxy         : X_Id;
                  Found_Version : Natural;
               begin
                  Pointer_X := X;
                  Pointer_Y := Y;
                  Find_Target (X, Y, Found, Proxy, Found_Version);
                  if Found /= Target then
                     if Target /= None then
                        Send (Leave, Source, 0, 0, 0, 0);
                     end if;
                     Target := Found;
                     Target_Proxy := Proxy;
                     Target_Version := Found_Version;
                     Accepted := False;
                     Awaiting_Status := False;
                     Position_Owed := False;
                     Show_Cursor;
                     if Target /= None then
                        Send (Enter, Source, X_Id (Shift_Left (Unsigned_64 (Target_Version), 24)), Uri_Type, 0, 0);
                     end if;
                  end if;
                  Send_Position;
               end Moved_To;

               --  Answer a program asking for the files (or which forms they come in).
               procedure Serve (Event : X_Event) is
                  Requestor : constant X_Id := X_Id (Event.Data (5));
                  Asked_For : constant X_Id := X_Id (Event.Data (7));
                  Property  : X_Id := X_Id (Event.Data (8));
                  Reply     : aliased X_Event;
               begin
                  if Property = None then
                     Property := Asked_For;
                  end if;
                  if Asked_For = Uri_Type then
                     Ignored :=
                       X_Change_Property
                         (Display, Requestor, Property, Uri_Type, 8, Replace_Mode, Uri_Bytes'Address,
                          C.int (Uris'Length));
                  elsif Asked_For = Targets_Atom then
                     declare
                        Forms : aliased constant array (1 .. 2) of X_Id := [Targets_Atom, Uri_Type];
                     begin
                        Ignored :=
                          X_Change_Property
                            (Display, Requestor, Property, Atom_Type, 32, Replace_Mode, Forms'Address, 2);
                     end;
                  elsif Asked_For = Delete_Atom then
                     --  A move: the program that took the files moved them.
                     Ignored :=
                       X_Change_Property
                         (Display, Requestor, Property, Null_Atom, 32, Replace_Mode, System.Null_Address, 0);
                  else
                     Property := None;
                  end if;
                  Reply.Data (0) := Selection_Notify;
                  Reply.Data (2) := 1;
                  Reply.Data (4) := Unsigned_64 (Requestor);
                  Reply.Data (5) := Event.Data (6);
                  Reply.Data (6) := Unsigned_64 (Asked_For);
                  Reply.Data (7) := Unsigned_64 (Property);
                  Reply.Data (8) := Event.Data (9);
                  Ignored := X_Send_Event (Display, Requestor, 0, 0, Reply'Access);
                  Ignored := X_Flush (Display);
               end Serve;

               procedure Heard_Status (Event : X_Event) is
               begin
                  if X_Id (Event.Data (7)) = Target then
                     Accepted := (Event.Data (8) and 1) = 1;
                     Accepted_Action := X_Id (Event.Data (11));
                     Awaiting_Status := False;
                     Show_Cursor;
                     if Position_Owed then
                        Position_Owed := False;
                        Send_Position;
                     end if;
                  end if;
               end Heard_Status;

               --  The next event, waiting at most until Deadline; False when none came.
               function Next (Event : aliased in out X_Event; Deadline : Ada.Calendar.Time) return Boolean is
                  use type Ada.Calendar.Time;
               begin
                  loop
                     if X_Pending (Display) > 0 then
                        Ignored := X_Next_Event (Display, Event'Access);
                        return True;
                     end if;
                     exit when Ada.Calendar.Clock >= Deadline;
                     delay 0.004;
                  end loop;
                  return False;
               end Next;

               Event   : aliased X_Event;
               Done    : Boolean := False;
               Dropped : Boolean := False;
            begin
               --  The press's pointer grab belongs to the window library's
               --  connection: given up there, it can be taken here.
               Ignored := X_Ungrab_Pointer (Own_Display, 0);
               Ignored := X_Flush (Own_Display);
               Ignored := X_Set_Owner (Display, Selection, Source, 0);
               if X_Grab_Pointer
                    (Display, Root, 0, Button_Press_Mask + Button_Release_Mask + Pointer_Motion_Mask, Grab_Async,
                     Grab_Async, None, No_Drop, 0) /= Grab_Success
               then
                  Ignored := X_Destroy_Window (Display, Source);
                  Ignored := X_Close_Display (Display);
                  return Not_Started;
               end if;
               Ignored := X_Grab_Keyboard (Display, Root, 0, Grab_Async, Grab_Async, 0);
               declare
                  Root_Back  : aliased X_Id;
                  Child      : aliased X_Id;
                  X, Y       : aliased C.int;
                  Win_X      : aliased C.int;
                  Win_Y      : aliased C.int;
                  Mask       : aliased C.unsigned;
               begin
                  if X_Query_Pointer
                       (Display, Root, Root_Back'Access, Child'Access, X'Access, Y'Access, Win_X'Access, Win_Y'Access,
                        Mask'Access) /= 0
                  then
                     Shifted := (Mask and Shift_Mask) /= 0;
                     Moved_To (X, Y);
                  end if;
               end;
               --  Until the button comes up or Escape; a drag left hanging
               --  for an hour ends there.
               while not Done loop
                  exit when not Next (Event, Ada.Calendar."+" (Ada.Calendar.Clock, 3600.0));
                  case Low (Event.Data (0)) is
                     when Motion_Event =>
                        Time := X_Id (Event.Data (7));
                        Shifted := (Low (Event.Data (10)) and Shift_Mask) /= 0;
                        Moved_To (Signed (Low (Event.Data (9))), Signed (High (Event.Data (9))));
                     when Button_Release_Event =>
                        Time := X_Id (Event.Data (7));
                        Done := True;
                     when Key_Press_Event =>
                        if High (Event.Data (10)) = Unsigned_32 (Escape_Code) then
                           if Target /= None then
                              Send (Leave, Source, 0, 0, 0, 0);
                              Target := None;
                           end if;
                           Done := True;
                        end if;
                     when Selection_Request =>
                        Serve (Event);
                     when Client_Message =>
                        if X_Id (Event.Data (5)) = Status then
                           Heard_Status (Event);
                        end if;
                     when others =>
                        null;
                  end case;
               end loop;
               --  The button came up: an answer still owed is waited for briefly.
               if Target /= None and then Awaiting_Status then
                  declare
                     Deadline : constant Ada.Calendar.Time := Ada.Calendar."+" (Ada.Calendar.Clock, 1.0);
                  begin
                     while Awaiting_Status and then Next (Event, Deadline) loop
                        if Low (Event.Data (0)) = Client_Message and then X_Id (Event.Data (5)) = Status then
                           Heard_Status (Event);
                        elsif Low (Event.Data (0)) = Selection_Request then
                           Serve (Event);
                        end if;
                     end loop;
                  end;
               end if;
               Ignored := X_Ungrab_Pointer (Display, Time);
               Ignored := X_Ungrab_Keyboard (Display, Time);
               Ignored := X_Flush (Display);
               if Target /= None and then Accepted then
                  Send (Drop, Source, 0, Time, 0, 0);
                  Dropped := True;
               elsif Target /= None then
                  Send (Leave, Source, 0, 0, 0, 0);
               end if;
               --  Dropped: the program takes the files, asking for them, and
               --  says when it is done; one that never says is not waited
               --  for long.
               if Dropped then
                  declare
                     Deadline : constant Ada.Calendar.Time := Ada.Calendar."+" (Ada.Calendar.Clock, 15.0);
                     Over     : Boolean := False;
                  begin
                     Result := (if Accepted_Action = Move_Action then Moved else Copied);
                     while not Over and then Next (Event, Deadline) loop
                        if Low (Event.Data (0)) = Selection_Request then
                           Serve (Event);
                        elsif Low (Event.Data (0)) = Client_Message and then X_Id (Event.Data (5)) = Finished then
                           Over := True;
                           if Target_Version >= 5 then
                              if (Event.Data (8) and 1) = 0 then
                                 Result := Cancelled;
                              elsif X_Id (Event.Data (9)) = Move_Action then
                                 Result := Moved;
                              else
                                 Result := Copied;
                              end if;
                           end if;
                        end if;
                     end loop;
                  end;
               end if;
               Ignored := X_Free_Cursor (Display, Hand);
               Ignored := X_Free_Cursor (Display, No_Drop);
               Ignored := X_Destroy_Window (Display, Source);
               Ignored := X_Close_Display (Display);
               return Result;
            end;
         end;
      end;
   end Start;

end Hostkit.Drag_Out;
