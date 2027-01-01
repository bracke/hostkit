with Ada.Calendar;
with Ada.Environment_Variables;
with Ada.Strings.Fixed;
with Ada.Unchecked_Conversion;
with Interfaces.C.Strings;
with System.Storage_Elements;
with Hostkit_Test_Skips;

--  Linux: Put takes a selection and a thread answers for it. A private
--  selection stands in for CLIPBOARD, so the person's clipboard is left
--  alone, and this test asks for it as a program pasting does, on an X
--  connection of its own (libxcb): the forms offered, the HTML, the plain
--  text, a form not offered, a replacement, and the selection taken back
--  after another program took it.
separate (Hostkit_Shell_Cases)
procedure Test_Formatted_Text_Is_Served_On_X11
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   package C renames Interfaces.C;
   use type System.Address;
   use type C.int;
   use type Interfaces.Unsigned_32;
   use type Interfaces.Unsigned_8;
   subtype Id is Interfaces.Unsigned_32;

   Selection_Name : constant String := "HOSTKIT_TEST_SELECTION";
   E_Acute : constant String := Character'Val (16#C3#) & Character'Val (16#A9#);

   function dlopen (Name : C.Strings.chars_ptr; Flags : C.int) return System.Address
     with Import, Convention => C, External_Name => "dlopen";
   function dlsym (Handle : System.Address; Name : C.Strings.chars_ptr) return System.Address
     with Import, Convention => C, External_Name => "dlsym";
   procedure free (Block : System.Address)
     with Import, Convention => C, External_Name => "free";

   type Connect_Function is access function (Name : C.Strings.chars_ptr; Screen : System.Address)
     return System.Address with Convention => C;
   type Address_Of_Function is access function (Connection : System.Address) return System.Address
     with Convention => C;
   type Int_Of_Function is access function (Connection : System.Address) return C.int with Convention => C;
   type Id_Of_Function is access function (Connection : System.Address) return Id with Convention => C;
   type Create_Window_Function is access function
     (Connection : System.Address; Depth : C.unsigned_char; Window, Parent : Id; X, Y : C.short;
      Width, Height, Border, Class : C.unsigned_short; Visual, Mask : Id; Values : System.Address)
      return C.unsigned with Convention => C;
   type Intern_Function is access function
     (Connection : System.Address; Only : C.unsigned_char; Length : C.unsigned_short; Name : System.Address)
      return C.unsigned with Convention => C;
   type Reply_Function is access function (Connection : System.Address; Cookie : C.unsigned; Error : System.Address)
     return System.Address with Convention => C;
   type Convert_Function is access function
     (Connection : System.Address; Requestor, Selection, Target, Property, Time : Id) return C.unsigned
     with Convention => C;
   type Set_Owner_Function is access function (Connection : System.Address; Owner, Selection, Time : Id)
     return C.unsigned with Convention => C;
   type Get_Property_Function is access function
     (Connection : System.Address; Delete : C.unsigned_char; Window, Property, Kind, Offset, Length : Id)
      return C.unsigned with Convention => C;
   type Get_Owner_Function is access function (Connection : System.Address; Selection : Id) return C.unsigned
     with Convention => C;
   type Send_Event_Function is access function
     (Connection : System.Address; Propagate : C.unsigned_char; Target, Mask : Id; Event : System.Address)
      return C.unsigned with Convention => C;
   type Value_Function is access function (Reply : System.Address) return System.Address with Convention => C;
   type Value_Length_Function is access function (Reply : System.Address) return C.int with Convention => C;

   Library : System.Address := System.Null_Address;

   generic
      type Subprogram is private;
   function Get (Name : String) return Subprogram;
   function Get (Name : String) return Subprogram is
      function Convert is new Ada.Unchecked_Conversion (System.Address, Subprogram);
      Text : C.Strings.chars_ptr := C.Strings.New_String (Name);
      Found : constant System.Address := dlsym (Library, Text);
   begin
      C.Strings.Free (Text);
      return Convert (Found);
   end Get;
begin
   if Hostkit.Host.Current /= Hostkit.Host.Linux then
      return;
   end if;
   if Ada.Environment_Variables.Value ("DISPLAY", "") = "" then
      Hostkit_Test_Skips.Skip ("Test_Formatted_Text_Is_Served_On_X11", "needs an X display");
      return;
   end if;
   declare
      Name : C.Strings.chars_ptr := C.Strings.New_String ("libxcb.so.1");
   begin
      Library := dlopen (Name, 2);
      C.Strings.Free (Name);
   end;
   Assert (Library /= System.Null_Address, "libxcb");
   declare
      function Get_Connect is new Get (Connect_Function);
      function Get_Address_Of is new Get (Address_Of_Function);
      function Get_Int_Of is new Get (Int_Of_Function);
      function Get_Id_Of is new Get (Id_Of_Function);
      function Get_Create is new Get (Create_Window_Function);
      function Get_Intern is new Get (Intern_Function);
      function Get_Reply is new Get (Reply_Function);
      function Get_Convert is new Get (Convert_Function);
      function Get_Set_Owner is new Get (Set_Owner_Function);
      function Get_Get_Property is new Get (Get_Property_Function);
      function Get_Value is new Get (Value_Function);
      function Get_Get_Owner is new Get (Get_Owner_Function);
      function Get_Send is new Get (Send_Event_Function);
      X_Get_Owner : constant Get_Owner_Function := Get_Get_Owner ("xcb_get_selection_owner");
      X_Owner_Reply : constant Reply_Function := Get_Reply ("xcb_get_selection_owner_reply");
      X_Send : constant Send_Event_Function := Get_Send ("xcb_send_event");
      function Get_Value_Length is new Get (Value_Length_Function);
      X_Connect : constant Connect_Function := Get_Connect ("xcb_connect");
      X_Setup : constant Address_Of_Function := Get_Address_Of ("xcb_get_setup");
      X_Poll : constant Address_Of_Function := Get_Address_Of ("xcb_poll_for_event");
      X_Flush : constant Int_Of_Function := Get_Int_Of ("xcb_flush");
      X_Generate : constant Id_Of_Function := Get_Id_Of ("xcb_generate_id");
      X_Create : constant Create_Window_Function := Get_Create ("xcb_create_window");
      X_Intern : constant Intern_Function := Get_Intern ("xcb_intern_atom");
      X_Intern_Reply : constant Reply_Function := Get_Reply ("xcb_intern_atom_reply");
      X_Convert : constant Convert_Function := Get_Convert ("xcb_convert_selection");
      X_Set_Owner : constant Set_Owner_Function := Get_Set_Owner ("xcb_set_selection_owner");
      X_Get_Property : constant Get_Property_Function := Get_Get_Property ("xcb_get_property");
      X_Property_Reply : constant Reply_Function := Get_Reply ("xcb_get_property_reply");
      X_Value : constant Value_Function := Get_Value ("xcb_get_property_value");
      X_Value_Length : constant Value_Length_Function := Get_Value_Length ("xcb_get_property_value_length");
      Connection : constant System.Address := X_Connect (C.Strings.Null_Ptr, System.Null_Address);
      Ignored : C.unsigned;
      Ignored_Flush : C.int;

      function Atom (Name : String) return Id is
         Bytes : aliased constant String := Name;
         Reply : constant System.Address :=
           X_Intern_Reply (Connection, X_Intern (Connection, 0, C.unsigned_short (Bytes'Length), Bytes'Address),
                           System.Null_Address);
         Result : Id := 0;
      begin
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

      Selection : constant Id := Atom (Selection_Name);
      Landing : constant Id := Atom ("HOSTKIT_TEST_LANDING");
      Window : constant Id := X_Generate (Connection);

      --  The selection in the form Target, as a program pasting asks for
      --  it: its bytes, or "(refused)" when the owner said no.
      function Ask (Target : String; Straight_To : Id := 0) return String is
         use type Ada.Calendar.Time;
         Wanted : constant Id := Atom (Target);
         Deadline : constant Ada.Calendar.Time := Ada.Calendar.Clock + 5.0;
         Answer : Id := 0;
         Heard : Boolean := False;
      begin
         if Straight_To = 0 then
            Ignored := X_Convert (Connection, Window, Selection, Wanted, Landing, 0);
         else
            --  A request sent to a window as the server would send it.
            declare
               Request : aliased array (0 .. 7) of Id := [30, 0, Straight_To, Window, Selection, Wanted, Landing, 0];
            begin
               Ignored := X_Send (Connection, 0, Straight_To, 0, Request'Address);
            end;
         end if;
         Ignored_Flush := X_Flush (Connection);
         while not Heard and then Ada.Calendar.Clock < Deadline loop
            declare
               Event : constant System.Address := X_Poll (Connection);
            begin
               if Event = System.Null_Address then
                  delay 0.005;
               else
                  declare
                     Kind : Interfaces.Unsigned_8 with Import, Address => Event;
                     Words : array (0 .. 7) of Id with Import, Address => Event;
                  begin
                     if (Kind and 16#7F#) = 31 and then Words (4) = Wanted then
                        Heard := True;
                        Answer := Words (5);
                     end if;
                  end;
                  free (Event);
               end if;
            end;
         end loop;
         if not Heard then
            return "(no answer)";
         elsif Answer = 0 then
            return "(refused)";
         end if;
         declare
            Reply : constant System.Address := X_Property_Reply
              (Connection, X_Get_Property (Connection, 1, Window, Landing, 0, 0, 1_000_000), System.Null_Address);
         begin
            if Reply = System.Null_Address then
               return "(no property)";
            end if;
            declare
               Length : constant Natural := Natural (X_Value_Length (Reply));
               Format : Interfaces.Unsigned_8 with Import, Address => System.Storage_Elements."+" (Reply, 1);
               Bytes : String (1 .. (if Format = 32 then 4 else 1) * Length)
                 with Import, Address => X_Value (Reply);
               Result : constant String := Bytes;
            begin
               free (Reply);
               return Result;
            end;
         end;
      end Ask;

      Html : constant String := "<p><b>Bold</b> " & E_Acute & "</p>";
      Plain : constant String := "Bold " & E_Acute;
   begin
      declare
         use System.Storage_Elements;
         Setup : constant System.Address := X_Setup (Connection);
         Vendor_Length : Interfaces.Unsigned_16 with Import, Address => Setup + 24;
         Formats : Interfaces.Unsigned_8 with Import, Address => Setup + 29;
         Root : Id with Import,
           Address => Setup + Storage_Offset (40 + (Natural (Vendor_Length) + 3) / 4 * 4 + 8 * Natural (Formats));
      begin
         Ignored := X_Create (Connection, 0, Window, Root, 0, 0, 1, 1, 0, 2, 0, 0, System.Null_Address);
      end;
      Hostkit.Rich_Clipboard.Use_Selection (Selection_Name);
      Assert (Hostkit.Rich_Clipboard.Put (Html, Plain), "the selection taken");
      declare
         Offered : constant String := Ask ("TARGETS");
         --  The atoms as four bytes each, the host's order.
         function Has (Name : String) return Boolean is
            Wanted : constant Id := Atom (Name);
         begin
            for I in 0 .. Offered'Length / 4 - 1 loop
               declare
                  Word : Id with Import, Address => Offered (Offered'First + 4 * I)'Address;
               begin
                  if Word = Wanted then
                     return True;
                  end if;
               end;
            end loop;
            return False;
         end Has;
      begin
         Assert (Has ("text/html") and then Has ("UTF8_STRING") and then Has ("text/plain;charset=utf-8")
                 and then Has ("TARGETS") and then not Has ("image/png"), "the forms offered");
      end;
      Assert (Ask ("text/html") = "<meta charset=""utf-8"">" & Html, "the HTML: " & Ask ("text/html"));
      Assert (Ask ("UTF8_STRING") = Plain and then Ask ("text/plain") = Plain
              and then Ask ("text/plain;charset=utf-8") = Plain, "the plain text: " & Ask ("UTF8_STRING"));
      Assert (Ask ("image/png") = "(refused)", "a form not offered: " & Ask ("image/png"));
      --  Replaced, and a long text in one property.
      declare
         Long : constant String := [1 .. 90_000 => 'x'];
      begin
         Assert (Hostkit.Rich_Clipboard.Put ("<i>" & Long & "</i>", Long), "replaced");
         Assert (Ask ("UTF8_STRING") = Long and then Ada.Strings.Fixed.Index (Ask ("text/html"), "<i>x") > 0,
                 "the replacement served whole");
      end;
      --  Another program takes it: what was served is no longer given, even
      --  to a request sent to the old owner's window. The next Put takes it
      --  back.
      declare
         Reply : constant System.Address :=
           X_Owner_Reply (Connection, X_Get_Owner (Connection, Selection), System.Null_Address);
         Owner : Id := 0;
      begin
         if Reply /= System.Null_Address then
            declare
               Words : array (0 .. 2) of Id with Import, Address => Reply;
            begin
               Owner := Words (2);
            end;
            free (Reply);
         end if;
         Assert (Owner /= 0 and then Owner /= Window, "Hostkit's window the owner");
         Ignored := X_Set_Owner (Connection, Window, Selection, 0);
         Ignored_Flush := X_Flush (Connection);
         delay 0.2;
         Assert (Ask ("UTF8_STRING", Straight_To => Owner) = "(refused)",
                 "served after another program took it");
      end;
      Assert (Hostkit.Rich_Clipboard.Put ("<p>Again</p>", "Again"), "taken back");
      Assert (Ask ("UTF8_STRING") = "Again", "served again: " & Ask ("UTF8_STRING"));
      Hostkit.Rich_Clipboard.Use_Selection ("");
   end;
end Test_Formatted_Text_Is_Served_On_X11;
