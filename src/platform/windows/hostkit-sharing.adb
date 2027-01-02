with Ada.Strings.Unbounded;
with Ada.Unchecked_Conversion;
with Interfaces.C;
with System;
with Hostkit.Windows_Paths;

--  Simple MAPI, found at run time: mapi32.dll has MAPISendMailW from Windows 8 on.
package body Hostkit.Sharing is

   use type Interfaces.C.unsigned_long;
   use type System.Address;

   subtype ULONG is Interfaces.C.unsigned_long;

   --  MapiFileDescW.
   type File_Description is record
      Reserved  : ULONG := 0;
      Flags     : ULONG := 0;
      Position  : ULONG := ULONG'Last;
      Path      : System.Address := System.Null_Address;
      Name      : System.Address := System.Null_Address;
      File_Type : System.Address := System.Null_Address;
   end record
     with Convention => C;

   type File_Descriptions is array (Positive range <>) of File_Description with Convention => C;

   --  MapiMessageW.
   type Message is record
      Reserved         : ULONG := 0;
      Subject          : System.Address := System.Null_Address;
      Note_Text        : System.Address := System.Null_Address;
      Message_Type     : System.Address := System.Null_Address;
      Date_Received    : System.Address := System.Null_Address;
      Conversation     : System.Address := System.Null_Address;
      Flags            : ULONG := 0;
      Originator       : System.Address := System.Null_Address;
      Recipient_Count  : ULONG := 0;
      Recipients       : System.Address := System.Null_Address;
      File_Count       : ULONG := 0;
      Files            : System.Address := System.Null_Address;
   end record
     with Convention => C;

   type Send_Mail is access function
     (Session, Window : System.Address; Item : access Message; Flags, Reserved : ULONG) return ULONG
     with Convention => Stdcall;

   function To_Send_Mail is new Ada.Unchecked_Conversion (System.Address, Send_Mail);

   function Load_Library (Name : System.Address) return System.Address
     with Import, Convention => Stdcall, External_Name => "LoadLibraryW";

   function Get_Proc_Address (Module, Name : System.Address) return System.Address
     with Import, Convention => Stdcall, External_Name => "GetProcAddress";

   MAPI_LOGON_UI     : constant ULONG := 1;
   MAPI_DIALOG       : constant ULONG := 8;
   MAPI_USER_ABORT   : constant ULONG := 1;
   MAPI_SUCCESS      : constant ULONG := 0;

   --  The address of MAPISendMailW; null where there is none.
   function Found_Send_Mail return System.Address is
      Library : constant Wide_String := "mapi32.dll" & Wide_Character'Val (0);
      Name    : constant String := "MAPISendMailW" & ASCII.NUL;
      Module  : constant System.Address := Load_Library (Library'Address);
   begin
      return (if Module = System.Null_Address then Module else Get_Proc_Address (Module, Name'Address));
   end Found_Send_Mail;

   function Can_Mail return Boolean is (Found_Send_Mail /= System.Null_Address);

   function Mail (Paths : String_Vectors.Vector) return Boolean is
      type Text_Access is access Wide_String;
      Send         : constant System.Address := Found_Send_Mail;
      Descriptions : File_Descriptions (1 .. Natural (Paths.Length));
      --  Kept until the process ends: a helper sends one message and ends.
      Text         : Text_Access;
      Item         : aliased Message;
      Answer       : ULONG;
   begin
      if Paths.Is_Empty or else Send = System.Null_Address then
         return False;
      end if;
      for Index in Descriptions'Range loop
         Text := new Wide_String'
           (Hostkit.Windows_Paths.From_UTF_8
              (Ada.Strings.Unbounded.To_String (Paths (Paths.First_Index + Index - 1)))
            & Wide_Character'Val (0));
         Descriptions (Index).Path := Text.all'Address;
      end loop;
      Item.File_Count := Descriptions'Length;
      Item.Files := Descriptions'Address;
      Answer := To_Send_Mail (Send)
        (System.Null_Address, System.Null_Address, Item'Access, MAPI_LOGON_UI + MAPI_DIALOG, 0);
      return Answer in MAPI_SUCCESS | MAPI_USER_ABORT;
   end Mail;

   function Can_Send_By_Bluetooth return Boolean is (False);

   function Send_By_Bluetooth (Paths : String_Vectors.Vector) return Boolean is
      pragma Unreferenced (Paths);
   begin
      return False;
   end Send_By_Bluetooth;

end Hostkit.Sharing;
