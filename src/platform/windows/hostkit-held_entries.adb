with Hostkit.Errors;
with Hostkit.Fs;
with Hostkit.Win32;
with Hostkit.Windows_Errors;
with Hostkit.Windows_Paths;
with Interfaces;
with Interfaces.C;
with System;
with System.Storage_Elements;

--  Each entry named beneath the final path of the directory held: held
--  without FILE_SHARE_DELETE, neither it nor a directory above it can be
--  renamed or replaced, so that path stays the directory's own.
package body Hostkit.Held_Entries is
   use Hostkit.Descriptors;
   use Hostkit.Win32;
   use type Interfaces.C.int;
   use type Interfaces.C.unsigned_long;
   use type System.Address;

   File_Type_Disk  : constant DWORD := 1;
   Share_No_Delete : constant DWORD := File_Share_Read + File_Share_Write;
   No_Descriptor   : constant Descriptor := From_Native_Value (-1);

   function Handle_Of (Item : Descriptor) return HANDLE is
     (System.Storage_Elements.To_Address
        (System.Storage_Elements.Integer_Address (Interfaces.Unsigned_64'Mod (Native_Value (Item)))));

   function To_Descriptor (Object : HANDLE) return Descriptor is
     (From_Native_Value (Long_Long_Integer (System.Storage_Elements.To_Integer (Object))));

   function Is_Entry_Name (Name : String) return Boolean is
     (Name not in "" | "." | ".."
      and then (for all C of Name => C not in '/' | '\' | ':' | ASCII.NUL));

   --  The path of the entry Name in a directory held open; "" when the name
   --  is none or the host does not say where the directory is.
   function Path_In (Folder : Descriptor; Name : String) return String is
   begin
      if not Is_Valid (Folder) or else not Is_Entry_Name (Name) then
         return "";
      end if;
      declare
         Count : constant DWORD := Get_Final_Path_Name (Handle_Of (Folder), System.Null_Address, 0, 0);
      begin
         if Count = 0 then
            Hostkit.Errors.Set_Errno_From_Last_Error;
            return "";
         end if;
         declare
            Buffer  : aliased Wide_String (1 .. Natural (Count) + 1);
            Written : constant DWORD := Get_Final_Path_Name (Handle_Of (Folder), Buffer'Address, Count + 1, 0);
         begin
            if Written = 0 or else Written > Count then
               return "";
            end if;
            declare
               Base : constant String := Hostkit.Windows_Paths.To_UTF_8 (Buffer (1 .. Natural (Written)));
            begin
               return Base & (if Base (Base'Last) = '\' then "" else "\") & Name;
            end;
         end;
      end;
   end Path_In;

   function Open
     (Path : String;
      Item : out Hostkit.Descriptors.Descriptor;
      Kind : out Entry_Kind) return Boolean
   is
      Object  : HANDLE;
      Info    : aliased By_Handle_File_Information;
      Error   : DWORD := 0;
      Refused : Boolean := True;
      Ignored : BOOL;
   begin
      Item := No_Descriptor;
      Kind := Other_Entry;
      if Path = "" or else (for some C of Path => C = ASCII.NUL) then
         return False;
      end if;
      declare
         Name : aliased constant Wide_String := Hostkit.Windows_Paths.Native (Path);
      begin
         Object := Create_File
           (Name'Address, Generic_Read, Share_No_Delete, System.Null_Address, Open_Existing,
            File_Flag_Backup_Semantics + File_Flag_Open_Reparse_Point, System.Null_Address);
      end;
      if Object = Invalid_Handle_Value then
         Hostkit.Errors.Set_Errno_From_Last_Error;
         return False;
      elsif Get_File_Type (Object) /= File_Type_Disk then
         Refused := False;
      elsif Get_File_Information (Object, Info'Access) = 0 then
         Error := Get_Last_Error;
      elsif not Is_Held_Link (Object, Info.Attributes, Error) then
         Kind := (if (Info.Attributes and File_Attribute_Directory) /= 0 then Directory else Regular_File);
         Refused := False;
      end if;
      if Refused then
         Ignored := Close_Handle (Object);
         Hostkit.Windows_Errors.Set_Errno_From (Interfaces.Unsigned_32 (Error));
         return False;
      end if;
      Item := To_Descriptor (Object);
      return True;
   end Open;

   function Open_In
     (Folder : Hostkit.Descriptors.Descriptor;
      Name   : String;
      Item   : out Hostkit.Descriptors.Descriptor;
      Kind   : out Entry_Kind) return Boolean
   is (Open (Path_In (Folder, Name), Item, Kind));

   function Create_In
     (Folder : Hostkit.Descriptors.Descriptor;
      Name   : String;
      Item   : out Hostkit.Descriptors.Descriptor) return Boolean
   is
      Path : constant String := Path_In (Folder, Name);
   begin
      Item := No_Descriptor;
      return Path /= "" and then Open_File (Path, Open_Write_Exclusive, Item);
   end Create_In;

   function Move_In
     (Folder : Hostkit.Descriptors.Descriptor;
      From   : String;
      To     : String) return Boolean
   is
      Source : constant String := Path_In (Folder, From);
      Target : constant String := Path_In (Folder, To);
   begin
      return Source /= "" and then Target /= "" and then Hostkit.Fs.Move_No_Replace (Source, Target);
   end Move_In;

   function Delete_In
     (Folder : Hostkit.Descriptors.Descriptor;
      Name   : String) return Boolean
   is
      Path : constant String := Path_In (Folder, Name);
   begin
      if Path = "" then
         return False;
      elsif Hostkit.Fs.Is_Link (Path) then
         return Hostkit.Fs.Delete_Link (Path);
      end if;
      return Hostkit.Fs.Delete_File (Path);
   end Delete_In;

end Hostkit.Held_Entries;
