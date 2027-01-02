with Hostkit.Errors;
with Hostkit.Win32;
with Hostkit.Windows_Errors;
with Hostkit.Windows_Paths;
with Interfaces.C;
with System;
with System.Storage_Elements;

package body Hostkit.Regular_Files is
   use Hostkit.Win32;
   use type Interfaces.C.int;
   use type Interfaces.C.long_long;
   use type Interfaces.C.unsigned_long;
   use type System.Address;

   subtype C_Int is Interfaces.C.int;
   subtype C_DWord is Interfaces.C.unsigned_long;
   subtype C_Intptr is Interfaces.C.ptrdiff_t;
   subtype C_S64 is Interfaces.C.long_long;

   Share_All               : constant C_DWord := 7;
   Flag_Sequential         : constant C_DWord := 16#0800_0000#;
   Flag_Open_Reparse_Point : constant C_DWord := 16#0020_0000#;
   Attribute_Directory     : constant C_DWord := 16#10#;
   --  The UCRT's errno values for a refusal no Win32 call reported.
   E_Is_Dir                : constant := 21;
   E_Inval                 : constant := 22;
   File_Type_Disk          : constant C_DWord := 1;
   Open_Binary             : constant C_Int := 16#8000#;
   Fsctl_Set_Sparse        : constant C_DWord := 16#0009_00C4#;

   function Open_Os_Handle (Handle : C_Intptr; Flags : C_Int) return C_Int
     with Import, Convention => C, External_Name => "_open_osfhandle";
   --  Hostkit.Win32.Get_Osfhandle answers a HANDLE; this one keeps the
   --  intptr_t the CRT declares, which Handle_Of converts with a check.
   function Get_Os_Handle (Descriptor : C_Int) return C_Intptr
     with Import, Convention => C, External_Name => "_get_osfhandle";
   function Device_Io_Control
     (Handle     : System.Address;
      Code       : C_DWord;
      In_Buffer  : System.Address;
      In_Size    : C_DWord;
      Out_Buffer : System.Address;
      Out_Size   : C_DWord;
      Returned   : access C_DWord;
      Overlapped : System.Address) return C_Int
     with Import, Convention => Stdcall, External_Name => "DeviceIoControl";
   --  The wide open, with the permission argument it takes as a variadic one.
   function Wide_Open (Name : System.Address; Flags : C_Int; Permission : C_Int) return C_Int
     with Import, Convention => C_Variadic_2, External_Name => "_wopen";
   function Seek (Descriptor : C_Int; Offset : C_S64; Origin : C_Int) return C_S64
     with Import, Convention => C, External_Name => "_lseeki64";
   function Set_End_Of_File (Handle : System.Address) return C_Int
     with Import, Convention => Stdcall, External_Name => "SetEndOfFile";
   function Delete_File (Name : System.Address) return C_Int
     with Import, Convention => Stdcall, External_Name => "DeleteFileW";

   Create_New_File      : constant C_DWord := 1;
   Attribute_Normal     : constant C_DWord := 16#80#;
   Attribute_Sparse     : constant C_DWord := 16#200#;
   Attribute_Encrypted  : constant C_DWord := 16#4000#;
   Open_Write_Only      : constant C_Int := 16#0001#;
   Error_Not_Supported  : constant := 50;

   --  The Win32 handle under a C runtime descriptor.
   function Handle_Of (Descriptor : GNAT.OS_Lib.File_Descriptor) return System.Address is
     (System.Storage_Elements.To_Address
        (System.Storage_Elements.Integer_Address (Get_Os_Handle (C_Int (Descriptor)))));

   --  UTF-16 for the wide Win32 calls. Wide_Strings.Decode raises for any
   --  code point above U+FFFF (it does not emit surrogates), which made every
   --  path holding an emoji or other non-BMP character unopenable.
   function Wide (Value : String) return Wide_String renames Hostkit.Windows_Paths.Native;

   --  A regular file opened for reading or, Writing, for writing over what it
   --  holds: the descriptor is asked what it is, and anything else refused.
   function Open_Regular
     (Path         : String;
      Follow_Links : Boolean;
      Writing      : Boolean) return GNAT.OS_Lib.File_Descriptor
   is
      Flags      : C_DWord := Flag_Sequential;
      Handle     : System.Address := Invalid_Handle_Value;
      Info       : aliased By_Handle_File_Information;
      Descriptor : C_Int;
      Ignored    : C_Int;
   begin
      if not Follow_Links then
         Flags := Flags + Flag_Open_Reparse_Point;
      end if;
      declare
         Wide_Path : aliased Wide_String := Wide (Path);
      begin
         Handle := Create_File
           (Wide_Path'Address, (if Writing then Generic_Write else Generic_Read), Share_All, System.Null_Address,
            Open_Existing, Flags, System.Null_Address);
         if Handle = Invalid_Handle_Value then
            Hostkit.Errors.Set_Errno_From_Last_Error;
            return GNAT.OS_Lib.Invalid_FD;
         end if;
         --  Each refusal says why through errno, read before the handle is
         --  closed: a link (only a symbolic link or a junction, as
         --  Hostkit.Win32.Is_Held_Link reads the tag; a OneDrive placeholder
         --  or a deduplicated file is a regular file to read) is ELOOP, as
         --  O_NOFOLLOW's refusal is; a folder EISDIR; a device or a pipe
         --  EINVAL. Following links, the handle holds the target, which
         --  is refused the same way only when it is itself still a link.
         declare
            Refusal : C_DWord := 0;
            Cause   : Integer := E_Inval;
            Refused : Boolean := True;
         begin
            if Get_File_Information (Handle, Info'Access) = 0 then
               Refusal := Get_Last_Error;
            elsif Get_File_Type (Handle) /= File_Type_Disk then
               null;
            elsif Is_Held_Link (Handle, Info.Attributes, Refusal) then
               null;
            elsif (Info.Attributes and Attribute_Directory) /= 0 then
               Cause := E_Is_Dir;
            else
               Refused := False;
            end if;
            if Refused then
               Ignored := Close_Handle (Handle);
               Handle := Invalid_Handle_Value;
               if Refusal /= 0 then
                  Hostkit.Windows_Errors.Set_Errno_From (Interfaces.Unsigned_32 (Refusal));
               else
                  GNAT.OS_Lib.Set_Errno (Cause);
               end if;
               return GNAT.OS_Lib.Invalid_FD;
            end if;
         end;
         Descriptor := Open_Os_Handle
           (C_Intptr (System.Storage_Elements.To_Integer (Handle)),
            (if Writing then Open_Binary + Open_Write_Only else Open_Binary));
         if Descriptor < 0 then
            Ignored := Close_Handle (Handle);
            Handle := Invalid_Handle_Value;
            return GNAT.OS_Lib.Invalid_FD;
         end if;
         Handle := Invalid_Handle_Value;
         return GNAT.OS_Lib.File_Descriptor (Descriptor);
      end;
   exception
      when others =>
         if Handle /= Invalid_Handle_Value then
            Ignored := Close_Handle (Handle);
         end if;
         return GNAT.OS_Lib.Invalid_FD;
   end Open_Regular;

   function Open_Read
     (Path         : String;
      Follow_Links : Boolean;
      Supported    : out Boolean) return GNAT.OS_Lib.File_Descriptor is
   begin
      Supported := True;
      return Open_Regular (Path, Follow_Links, Writing => False);
   end Open_Read;

   function Open_In_Place (Path : String) return GNAT.OS_Lib.File_Descriptor is
     (Open_Regular (Path, Follow_Links => False, Writing => True));

   procedure Forget_Cached (Path : String) is
      Flag_No_Buffering : constant C_DWord := 16#2000_0000#;
      Wide_Path : aliased Wide_String := Wide (Path);
      Handle    : constant System.Address :=
        Create_File
          (Wide_Path'Address, Generic_Read, Share_All, System.Null_Address, Open_Existing,
           Flag_No_Buffering + Flag_Open_Reparse_Point, System.Null_Address);
      Ignored   : C_Int;
   begin
      if Handle /= Invalid_Handle_Value then
         Ignored := Close_Handle (Handle);
      end if;
   end Forget_Cached;

   --  An encrypted file is created by CreateFileW with
   --  FILE_ATTRIBUTE_ENCRYPTED (which _wopen cannot ask for), and checked to
   --  be encrypted before a byte is written to it: a volume without EFS may
   --  make it a plain file instead.
   function Create_Encrypted (Path : String) return GNAT.OS_Lib.File_Descriptor is
      Wide_Path  : aliased constant Wide_String := Wide (Path);
      Handle     : System.Address;
      Info       : aliased By_Handle_File_Information;
      Descriptor : C_Int;
      Ignored    : C_Int;
   begin
      --  No security attributes: the handle is not inherited.
      Handle := Create_File
        (Wide_Path'Address, Generic_Write, 0, System.Null_Address, Create_New_File,
         Attribute_Normal + Attribute_Encrypted, System.Null_Address);
      if Handle = Invalid_Handle_Value then
         Hostkit.Errors.Set_Errno_From_Last_Error;
         return GNAT.OS_Lib.Invalid_FD;
      end if;
      if Get_File_Information (Handle, Info'Access) = 0
        or else (Info.Attributes and Attribute_Encrypted) = 0
      then
         Ignored := Close_Handle (Handle);
         Ignored := Delete_File (Wide_Path'Address);
         Hostkit.Windows_Errors.Set_Errno_From (Error_Not_Supported);
         return GNAT.OS_Lib.Invalid_FD;
      end if;
      Descriptor := Open_Os_Handle
        (C_Intptr (System.Storage_Elements.To_Integer (Handle)), Open_Write_Only + Open_Binary);
      if Descriptor < 0 then
         Ignored := Close_Handle (Handle);
         Ignored := Delete_File (Wide_Path'Address);
         return GNAT.OS_Lib.Invalid_FD;
      end if;
      return GNAT.OS_Lib.File_Descriptor (Descriptor);
   end Create_Encrypted;

   --  Why the calling thread's last Win32 call failed, before Win32 folded it
   --  into one of its own codes.
   function Last_Nt_Status return Interfaces.C.unsigned_long
     with Import, Convention => Stdcall, External_Name => "RtlGetLastNtStatus";
   Status_Delete_Pending : constant C_DWord := 16#C000_0056#;

   --  _O_WRONLY, _O_CREAT, _O_EXCL and _O_NOINHERIT, binary; the
   --  permission is _S_IREAD, with _S_IWRITE when Mode lets the owner write.
   function Create_New
     (Path      : String;
      Mode      : Natural := 8#644#;
      Encrypted : Boolean := False) return GNAT.OS_Lib.File_Descriptor
   is
      Write_Only : constant C_Int := 16#0001#;
      No_Inherit : constant C_Int := 16#0080#;
      Create     : constant C_Int := 16#0100#;
      Exclusive  : constant C_Int := 16#0400#;
      Readable   : constant C_Int := 16#0100#;
      Writable   : constant C_Int := 16#0080#;
      Owner_Write : constant Natural := 8#200#;
      E_No_Ent    : constant := 2;
      E_Acces     : constant := 13;
      E_Exist     : constant := 17;
   begin
      if Path = "" or else (for some C of Path => C = ASCII.NUL) then
         return GNAT.OS_Lib.Invalid_FD;
      elsif Encrypted then
         return Create_Encrypted (Path);
      end if;
      declare
         Wide_Path  : aliased constant Wide_String := Wide (Path);
         Descriptor : constant C_Int := Wide_Open
           (Wide_Path'Address,
            Write_Only + Create + Exclusive + No_Inherit + Open_Binary,
            Readable + (if (Mode / Owner_Write) mod 2 = 1 then Writable else 0));
      begin
         if Descriptor >= 0 then
            return GNAT.OS_Lib.File_Descriptor (Descriptor);
         end if;
         --  _wopen reads CreateFileW's refusal through _dosmaperr, which
         --  folds a sharing violation and a write-protected medium into
         --  EACCES and a name too long into ENOENT. Those two came from
         --  CreateFileW, whose own reason is still the last error.
         --  A name whose file is being removed is refused as access denied; it
         --  is a taken name, free again a moment later.
         if GNAT.OS_Lib.Errno = E_Acces and then Last_Nt_Status = Status_Delete_Pending then
            GNAT.OS_Lib.Set_Errno (E_Exist);
         elsif GNAT.OS_Lib.Errno in E_Acces | E_No_Ent then
            Hostkit.Errors.Set_Errno_From_Last_Error;
         end if;
         return GNAT.OS_Lib.Invalid_FD;
      end;
   exception
      when others =>
         return GNAT.OS_Lib.Invalid_FD;
   end Create_New;

   --  FSCTL_SET_SPARSE once per file: the attribute it sets says whether
   --  this file already had it.
   function Skip_Zeros
     (Descriptor : GNAT.OS_Lib.File_Descriptor;
      Count      : Integer) return Boolean
   is
      Returned : aliased C_DWord := 0;
      Info     : aliased By_Handle_File_Information;
      Handle   : constant System.Address := Handle_Of (Descriptor);
   begin
      if Get_File_Information (Handle, Info'Access) = 0 then
         Hostkit.Errors.Set_Errno_From_Last_Error;
         return False;
      end if;
      if (Info.Attributes and Attribute_Sparse) = 0
        and then Device_Io_Control
          (Handle, Fsctl_Set_Sparse, System.Null_Address, 0, System.Null_Address, 0,
           Returned'Access, System.Null_Address) = 0
      then
         Hostkit.Errors.Set_Errno_From_Last_Error;
         return False;
      end if;
      return Seek (C_Int (Descriptor), C_S64 (Count), 1) >= 0;
   end Skip_Zeros;

   --  _chsize_s extends a file by writing zeros, which would allocate the
   --  trailing hole; SetEndOfFile at the current position (where _lseeki64
   --  left the handle) extends a sparse file without allocating.
   function Finish_Sparse (Descriptor : GNAT.OS_Lib.File_Descriptor) return Boolean is
      Position : constant C_S64 := Seek (C_Int (Descriptor), 0, 1);
   begin
      if Position < 0 then
         return False;
      elsif Set_End_Of_File (Handle_Of (Descriptor)) = 0 then
         Hostkit.Errors.Set_Errno_From_Last_Error;
         return False;
      end if;
      return True;
   end Finish_Sparse;
end Hostkit.Regular_Files;
