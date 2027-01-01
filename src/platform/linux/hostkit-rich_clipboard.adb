with Ada.Environment_Variables;
with Ada.Strings.Unbounded;
with Ada.Unchecked_Conversion;
with Interfaces;
with Interfaces.C;
with Interfaces.C.Strings;
with System;
with System.Storage_Elements;

--  X11's clipboard is held by the program that owns the CLIPBOARD selection,
--  which answers each program pasting with the form it asks for. Here that is
--  a window of an X connection of Hostkit's own, made on the first Put, and a
--  detached thread answers for it: TARGETS, TIMESTAMP, UTF8_STRING and
--  text/plain with the plain text, text/html with the HTML. A program on a
--  Wayland desktop that draws through XWayland is served the same way, as
--  the compositor bridges XWayland's clipboard to its own. With no X display
--  (DISPLAY unset) or no libxcb, Put refuses.
--
--  libxcb, not Xlib: it is safe to use from two threads, and an X error (a
--  requestor's window gone before the answer) comes back as an event to be
--  ignored, not the end of the program that Xlib's default handler makes it.
--  It is loaded when first needed, so a program that never copies formatted
--  text does not need it.
--
--  The thread is not an Ada task, as a library-level task that never ends
--  would keep the program from ending; it calls nothing but C and reads the
--  contents under a C mutex, with every check suppressed.
package body Hostkit.Rich_Clipboard is

   package C renames Interfaces.C;
   use Interfaces;
   use type System.Address;
   use type C.int;
   use type C.unsigned;
   use type C.short;

   function Windows_Document (Fragment : String) return String is separate;

   subtype Id is Unsigned_32;
   None : constant Id := 0;

   --  X's numbers.
   Selection_Clear   : constant := 29;
   Selection_Request : constant := 30;
   Selection_Notify  : constant := 31;
   Atom_Type         : constant Id := 4;
   Integer_Type      : constant Id := 19;
   Input_Only        : constant := 2;
   Replace_Mode      : constant := 0;

   --  What HTML goes on as: the fragment after a charset declaration, as
   --  GTK puts it, so a program reading it as a document reads UTF-8.
   Html_Head : constant String := "<meta charset=""utf-8"">";

   RTLD_NOW : constant C.int := 2;

   function dlopen (Name : C.Strings.chars_ptr; Flags : C.int) return System.Address
     with Import, Convention => C, External_Name => "dlopen";
   function dlsym (Handle : System.Address; Name : C.Strings.chars_ptr) return System.Address
     with Import, Convention => C, External_Name => "dlsym";
   function malloc (Size : C.size_t) return System.Address
     with Import, Convention => C, External_Name => "malloc";
   procedure free (Block : System.Address)
     with Import, Convention => C, External_Name => "free";
   function memcpy (Target, Source : System.Address; Size : C.size_t) return System.Address
     with Import, Convention => C, External_Name => "memcpy";

   type Thread_Id is new C.unsigned_long;
   type Thread_Body is access function (Argument : System.Address) return System.Address
     with Convention => C;
   function pthread_create
     (Thread : access Thread_Id; Attributes : System.Address; Start : Thread_Body; Argument : System.Address)
      return C.int
     with Import, Convention => C, External_Name => "pthread_create";
   function pthread_detach (Thread : Thread_Id) return C.int
     with Import, Convention => C, External_Name => "pthread_detach";
   function pthread_mutex_init (Mutex, Attributes : System.Address) return C.int
     with Import, Convention => C, External_Name => "pthread_mutex_init";
   function pthread_mutex_lock (Mutex : System.Address) return C.int
     with Import, Convention => C, External_Name => "pthread_mutex_lock";
   function pthread_mutex_unlock (Mutex : System.Address) return C.int
     with Import, Convention => C, External_Name => "pthread_mutex_unlock";

   --  libxcb's calls. A cookie, a struct of one unsigned int, is passed and
   --  returned as one.
   type Connect_Function is access function (Name : C.Strings.chars_ptr; Screen : access C.int)
     return System.Address
     with Convention => C;
   type Has_Error_Function is access function (Connection : System.Address) return C.int
     with Convention => C;
   type Address_Of_Function is access function (Connection : System.Address) return System.Address
     with Convention => C;
   type Id_Of_Function is access function (Connection : System.Address) return Id
     with Convention => C;
   type Create_Window_Function is access function
     (Connection : System.Address; Depth : C.unsigned_char; Window, Parent : Id; X, Y : C.short;
      Width, Height, Border : C.unsigned_short; Class : C.unsigned_short; Visual, Mask : Id;
      Values : System.Address) return C.unsigned
     with Convention => C;
   type Intern_Atom_Function is access function
     (Connection : System.Address; Only_If_Exists : C.unsigned_char; Length : C.unsigned_short;
      Name : System.Address) return C.unsigned
     with Convention => C;
   type Reply_Function is access function (Connection : System.Address; Cookie : C.unsigned; Error : System.Address)
     return System.Address
     with Convention => C;
   type Set_Owner_Function is access function (Connection : System.Address; Owner, Selection, Time : Id)
     return C.unsigned
     with Convention => C;
   type Get_Owner_Function is access function (Connection : System.Address; Selection : Id) return C.unsigned
     with Convention => C;
   type Change_Property_Function is access function
     (Connection : System.Address; Mode : C.unsigned_char; Window, Property, Kind : Id; Format : C.unsigned_char;
      Count : Id; Data : System.Address) return C.unsigned
     with Convention => C;
   type Send_Event_Function is access function
     (Connection : System.Address; Propagate : C.unsigned_char; Target, Mask : Id; Event : System.Address)
      return C.unsigned
     with Convention => C;
   type Flush_Function is access function (Connection : System.Address) return C.int
     with Convention => C;

   X_Connect         : Connect_Function;
   X_Has_Error       : Has_Error_Function;
   X_Get_Setup       : Address_Of_Function;
   X_Generate_Id     : Id_Of_Function;
   X_Create_Window   : Create_Window_Function;
   X_Intern_Atom     : Intern_Atom_Function;
   X_Intern_Reply    : Reply_Function;
   X_Set_Owner       : Set_Owner_Function;
   X_Get_Owner       : Get_Owner_Function;
   X_Get_Owner_Reply : Reply_Function;
   X_Change_Property : Change_Property_Function;
   X_Send_Event      : Send_Event_Function;
   X_Wait_For_Event  : Address_Of_Function;
   X_Flush           : Flush_Function;
   X_Maximum_Request : Id_Of_Function;

   --  The connection, its window and its atoms, made once.
   Tried      : Boolean := False;
   Ready      : Boolean := False;
   Connection : System.Address := System.Null_Address;
   Window     : Id := None;
   Targets, Timestamp, Utf8, Plain_Utf8, Plain_Text, Html_Type : Id := None;
   --  The longest property one request may set, in bytes.
   Most_Property : Natural := 0;
   --  The selection served: CLIPBOARD, or the test's (Use_Selection).
   Selection_Name : Ada.Strings.Unbounded.Unbounded_String :=
     Ada.Strings.Unbounded.To_Unbounded_String ("CLIPBOARD");

   --  Shared with the thread, under Lock: what is served, and whether it is
   --  still ours. Set_Sequence is the owner request's sequence number, so a
   --  SelectionClear made before it (from losing an earlier ownership) is
   --  told from one made after.
   Lock_Storage : aliased System.Storage_Elements.Storage_Array (1 .. 64) with Alignment => 16;
   Lock         : constant System.Address := Lock_Storage'Address;
   Owned        : Boolean := False with Volatile;
   Served       : Id := None with Volatile;
   Set_Sequence : Unsigned_16 := 0 with Volatile;
   Plain_Data, Html_Data : System.Address := System.Null_Address with Volatile;
   Plain_Length, Html_Length : Natural := 0 with Volatile;

   function Symbol (Handle : System.Address; Name : String) return System.Address is
      Text   : C.Strings.chars_ptr := C.Strings.New_String (Name);
      Result : constant System.Address := dlsym (Handle, Text);
   begin
      C.Strings.Free (Text);
      return Result;
   end Symbol;

   function Atom (Name : String) return Id is
      Bytes  : aliased constant String := Name;
      Reply  : System.Address;
      Result : Id := None;
   begin
      Reply := X_Intern_Reply
        (Connection, X_Intern_Atom (Connection, 0, C.unsigned_short (Bytes'Length), Bytes'Address),
         System.Null_Address);
      if Reply /= System.Null_Address then
         declare
            Words : array (0 .. 2) of Id with Import, Address => Reply;
         begin
            Result := Words (2);
         end;
         free (Reply);
      end if;
      return Result;
   end Atom;

   --  The thread: every event on the connection, until it breaks.
   function Serve (Argument : System.Address) return System.Address
     with Convention => C;

   function Serve (Argument : System.Address) return System.Address is
      pragma Suppress (All_Checks);
      pragma Unreferenced (Argument);
      Ignored : C.int;
      Ignored_Cookie : C.unsigned;
   begin
      loop
         declare
            Event : constant System.Address := X_Wait_For_Event (Connection);
         begin
            exit when Event = System.Null_Address;
            declare
               Kind  : Unsigned_8 with Import, Address => Event;
               Words : array (0 .. 7) of Id with Import, Address => Event;
            begin
               if (Kind and 16#7F#) = Selection_Clear then
                  --  Another program took it: nothing is served any more,
                  --  unless the loss was of an earlier ownership.
                  declare
                     Sequence : constant Unsigned_16 := Unsigned_16 (Shift_Right (Words (0), 16));
                  begin
                     Ignored := pthread_mutex_lock (Lock);
                     if Words (3) = Served and then Sequence - Set_Sequence < 16#8000# then
                        Owned := False;
                     end if;
                     Ignored := pthread_mutex_unlock (Lock);
                  end;
               elsif (Kind and 16#7F#) = Selection_Request then
                  declare
                     Time      : constant Id := Words (1);
                     Requestor : constant Id := Words (3);
                     Asked     : constant Id := Words (4);
                     Target    : constant Id := Words (5);
                     Property  : Id := Words (6);
                     Reply     : aliased array (0 .. 7) of Id := [others => 0];
                     Forms     : aliased array (1 .. 6) of Id := [others => 0];
                     Now       : aliased Id := 0;
                  begin
                     if Property = None then
                        Property := Target;
                     end if;
                     Ignored := pthread_mutex_lock (Lock);
                     if not Owned or else Asked /= Served then
                        Property := None;
                     elsif Target = Targets then
                        Forms := [Targets, Timestamp, Utf8, Plain_Utf8, Plain_Text, Html_Type];
                        Ignored_Cookie := X_Change_Property
                          (Connection, Replace_Mode, Requestor, Property, Atom_Type, 32, 6, Forms'Address);
                     elsif Target = Timestamp then
                        Ignored_Cookie := X_Change_Property
                          (Connection, Replace_Mode, Requestor, Property, Integer_Type, 32, 1, Now'Address);
                     elsif Target = Utf8 or else Target = Plain_Utf8 or else Target = Plain_Text then
                        Ignored_Cookie := X_Change_Property
                          (Connection, Replace_Mode, Requestor, Property, Target, 8, Id (Plain_Length), Plain_Data);
                     elsif Target = Html_Type then
                        Ignored_Cookie := X_Change_Property
                          (Connection, Replace_Mode, Requestor, Property, Target, 8, Id (Html_Length), Html_Data);
                     else
                        Property := None;
                     end if;
                     Ignored := pthread_mutex_unlock (Lock);
                     Reply (0) := Selection_Notify;
                     Reply (1) := Time;
                     Reply (2) := Requestor;
                     Reply (3) := Asked;
                     Reply (4) := Target;
                     Reply (5) := Property;
                     Ignored_Cookie := X_Send_Event (Connection, 0, Requestor, 0, Reply'Address);
                     Ignored := X_Flush (Connection);
                  end;
               end if;
            end;
            free (Event);
         end;
      end loop;
      return System.Null_Address;
   end Serve;

   --  Load libxcb, connect, make the window and start the thread, once.
   function Start return Boolean is
      generic
         type Subprogram is private;
      function Get (Library : System.Address; Name : String) return Subprogram;

      function Get (Library : System.Address; Name : String) return Subprogram is
         function Convert is new Ada.Unchecked_Conversion (System.Address, Subprogram);
      begin
         return Convert (Symbol (Library, Name));
      end Get;

      function Get_Connect is new Get (Connect_Function);
      function Get_Has_Error is new Get (Has_Error_Function);
      function Get_Address_Of is new Get (Address_Of_Function);
      function Get_Id_Of is new Get (Id_Of_Function);
      function Get_Create is new Get (Create_Window_Function);
      function Get_Intern is new Get (Intern_Atom_Function);
      function Get_Reply is new Get (Reply_Function);
      function Get_Set_Owner is new Get (Set_Owner_Function);
      function Get_Get_Owner is new Get (Get_Owner_Function);
      function Get_Change is new Get (Change_Property_Function);
      function Get_Send is new Get (Send_Event_Function);
      function Get_Flush is new Get (Flush_Function);

      Library_Name : C.Strings.chars_ptr;
      Library      : System.Address;
   begin
      if Tried then
         return Ready;
      end if;
      Tried := True;
      if Ada.Environment_Variables.Value ("DISPLAY", "") = "" then
         return False;
      end if;
      Library_Name := C.Strings.New_String ("libxcb.so.1");
      Library := dlopen (Library_Name, RTLD_NOW);
      C.Strings.Free (Library_Name);
      if Library = System.Null_Address then
         return False;
      end if;
      X_Connect := Get_Connect (Library, "xcb_connect");
      X_Has_Error := Get_Has_Error (Library, "xcb_connection_has_error");
      X_Get_Setup := Get_Address_Of (Library, "xcb_get_setup");
      X_Generate_Id := Get_Id_Of (Library, "xcb_generate_id");
      X_Create_Window := Get_Create (Library, "xcb_create_window");
      X_Intern_Atom := Get_Intern (Library, "xcb_intern_atom");
      X_Intern_Reply := Get_Reply (Library, "xcb_intern_atom_reply");
      X_Set_Owner := Get_Set_Owner (Library, "xcb_set_selection_owner");
      X_Get_Owner := Get_Get_Owner (Library, "xcb_get_selection_owner");
      X_Get_Owner_Reply := Get_Reply (Library, "xcb_get_selection_owner_reply");
      X_Change_Property := Get_Change (Library, "xcb_change_property");
      X_Send_Event := Get_Send (Library, "xcb_send_event");
      X_Wait_For_Event := Get_Address_Of (Library, "xcb_wait_for_event");
      X_Flush := Get_Flush (Library, "xcb_flush");
      X_Maximum_Request := Get_Id_Of (Library, "xcb_get_maximum_request_length");
      if X_Connect = null or else X_Has_Error = null or else X_Get_Setup = null or else X_Generate_Id = null
        or else X_Create_Window = null or else X_Intern_Atom = null or else X_Intern_Reply = null
        or else X_Set_Owner = null or else X_Get_Owner = null or else X_Get_Owner_Reply = null
        or else X_Change_Property = null or else X_Send_Event = null or else X_Wait_For_Event = null
        or else X_Flush = null or else X_Maximum_Request = null
      then
         return False;
      end if;
      Connection := X_Connect (C.Strings.Null_Ptr, null);
      if Connection = System.Null_Address or else X_Has_Error (Connection) /= 0 then
         return False;
      end if;
      declare
         use System.Storage_Elements;
         --  The first screen's root: the setup's 40 bytes, its vendor
         --  string padded to four, then eight bytes a pixmap format.
         Setup : constant System.Address := X_Get_Setup (Connection);
         Vendor_Length : Unsigned_16 with Import, Address => Setup + 24;
         Formats : Unsigned_8 with Import, Address => Setup + 29;
         Root : Id with Import,
           Address => Setup + Storage_Offset (40 + (Natural (Vendor_Length) + 3) / 4 * 4 + 8 * Natural (Formats));
         Thread : aliased Thread_Id;
         Ignored_Cookie : C.unsigned;
         Ignored : C.int;
      begin
         Window := X_Generate_Id (Connection);
         Ignored_Cookie := X_Create_Window
           (Connection, 0, Window, Root, -10, -10, 1, 1, 0, Input_Only, 0, 0, System.Null_Address);
         Targets := Atom ("TARGETS");
         Timestamp := Atom ("TIMESTAMP");
         Utf8 := Atom ("UTF8_STRING");
         Plain_Utf8 := Atom ("text/plain;charset=utf-8");
         Plain_Text := Atom ("text/plain");
         Html_Type := Atom ("text/html");
         --  Four bytes a unit; room kept for the request's own header.
         Most_Property := Natural (Unsigned_32'Min (X_Maximum_Request (Connection), 2 ** 28)) * 4 - 64;
         if Window = None or else Targets = None or else Html_Type = None
           or else pthread_mutex_init (Lock, System.Null_Address) /= 0
           or else pthread_create (Thread'Access, System.Null_Address, Serve'Access, System.Null_Address) /= 0
         then
            return False;
         end if;
         Ignored := pthread_detach (Thread);
         Ready := True;
      end;
      return Ready;
   end Start;

   --  Text in a block of C's, for the thread.
   function Copy (Text : String) return System.Address is
      Block   : constant System.Address := malloc (C.size_t (Natural'Max (Text'Length, 1)));
      Ignored : System.Address;
   begin
      if Block /= System.Null_Address and then Text'Length > 0 then
         Ignored := memcpy (Block, Text'Address, C.size_t (Text'Length));
      end if;
      return Block;
   end Copy;

   function Put (Fragment, Plain : String) return Boolean is
      Html    : constant String := Html_Head & Fragment;
      Ignored : C.int;
   begin
      if Fragment'Length + Plain'Length > Most_Bytes or else not Start
        or else Html'Length > Most_Property or else Plain'Length > Most_Property
      then
         return False;
      end if;
      declare
         Wanted    : constant Id := Atom (Ada.Strings.Unbounded.To_String (Selection_Name));
         New_Plain : constant System.Address := Copy (Plain);
         New_Html  : constant System.Address := Copy (Html);
         Cookie    : C.unsigned;
         Reply     : System.Address;
         Holder    : Id := None;
      begin
         if Wanted = None or else New_Plain = System.Null_Address or else New_Html = System.Null_Address then
            free (New_Plain);
            free (New_Html);
            return False;
         end if;
         Ignored := pthread_mutex_lock (Lock);
         free (Plain_Data);
         free (Html_Data);
         Plain_Data := New_Plain;
         Plain_Length := Plain'Length;
         Html_Data := New_Html;
         Html_Length := Html'Length;
         Served := Wanted;
         Owned := True;
         Cookie := X_Set_Owner (Connection, Window, Wanted, 0);
         Set_Sequence := Unsigned_16 (Cookie mod 2 ** 16);
         Ignored := pthread_mutex_unlock (Lock);
         --  Whether the server gave it: a program that took it with a later
         --  time keeps it.
         Reply := X_Get_Owner_Reply (Connection, X_Get_Owner (Connection, Wanted), System.Null_Address);
         if Reply /= System.Null_Address then
            declare
               Words : array (0 .. 2) of Id with Import, Address => Reply;
            begin
               Holder := Words (2);
            end;
            free (Reply);
         end if;
         if Holder /= Window then
            Ignored := pthread_mutex_lock (Lock);
            Owned := False;
            Ignored := pthread_mutex_unlock (Lock);
         end if;
         return Holder = Window;
      end;
   end Put;

   procedure Use_Selection (Name : String) is
   begin
      Selection_Name := Ada.Strings.Unbounded.To_Unbounded_String (if Name = "" then "CLIPBOARD" else Name);
   end Use_Selection;

end Hostkit.Rich_Clipboard;
