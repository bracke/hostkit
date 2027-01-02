with Interfaces.C;
with Interfaces.C.Strings;
with System;
with System.Storage_Elements;

with Hostkit.Darwin_Abi;
with Hostkit.Darwin_Symbols;

package body Hostkit.Regular_Files is
   use Hostkit.Darwin_Abi;
   use type GNAT.OS_Lib.File_Descriptor;
   use type Interfaces.C.int;
   use type Interfaces.C.long_long;
   use type Interfaces.C.Strings.chars_ptr;
   use type Interfaces.C.unsigned_short;
   use type System.Address;

   subtype File_Offset is Interfaces.C.long_long;

   function C_Open (Path : Interfaces.C.Strings.chars_ptr; Flags : C_Int) return C_Int
     with Import, Convention => C, External_Name => "open";
   --  open with its third argument, the mode, passed as the variadic one it
   --  is: Apple silicon passes a variadic argument on the stack, where a
   --  fixed one would go in a register open never reads.
   function C_Open_Mode (Path : Interfaces.C.Strings.chars_ptr; Flags : C_Int; Mode : C_Int) return C_Int
     with Import, Convention => C_Variadic_2, External_Name => "open";
   function C_Fstat (Descriptor : C_Int; Info : access Stat_Record) return C_Int
     with Import, Convention => C, External_Name => Hostkit.Darwin_Symbols.Fstat;
   function C_Lseek (Descriptor : C_Int; Offset : File_Offset; Origin : C_Int) return File_Offset
     with Import, Convention => C, External_Name => "lseek";
   function C_Truncate (Descriptor : C_Int; Length : File_Offset) return C_Int
     with Import, Convention => C, External_Name => "ftruncate";

   --  A regular file opened for reading or, Writing, for writing over what it
   --  holds: the descriptor is asked what it is, and anything else refused.
   function Open_Regular
     (Path         : String;
      Follow_Links : Boolean;
      Writing      : Boolean) return GNAT.OS_Lib.File_Descriptor
   is
      Name   : Interfaces.C.Strings.chars_ptr := Interfaces.C.Strings.Null_Ptr;
      Flags  : C_Int := O_Nonblock + O_Cloexec;
      Result : C_Int := -1;
      Info   : aliased Stat_Record;
   begin
      Name := Interfaces.C.Strings.New_String (Path);
      if not Follow_Links then
         Flags := Flags + O_Nofollow;
      end if;
      if Writing then
         Flags := Flags + O_Wronly;
      end if;
      Result := C_Open (Name, Flags);
      Interfaces.C.Strings.Free (Name);
      if Result < 0
        or else C_Fstat (Result, Info'Access) /= 0
        or else (Info.Mode and File_Type_Mask) /= Regular_File
      then
         if Result >= 0 then
            GNAT.OS_Lib.Close (GNAT.OS_Lib.File_Descriptor (Result));
         end if;
         return GNAT.OS_Lib.Invalid_FD;
      end if;
      return GNAT.OS_Lib.File_Descriptor (Result);
   exception
      when others =>
         if Result >= 0 then
            GNAT.OS_Lib.Close (GNAT.OS_Lib.File_Descriptor (Result));
         end if;
         if Name /= Interfaces.C.Strings.Null_Ptr then
            Interfaces.C.Strings.Free (Name);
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
      function C_Mmap
        (Address : System.Address; Length : Interfaces.C.size_t; Protection, Flags, Descriptor : C_Int;
         Offset  : File_Offset) return System.Address
        with Import, Convention => C, External_Name => "mmap";
      function C_Msync (Address : System.Address; Length : Interfaces.C.size_t; Flags : C_Int) return C_Int
        with Import, Convention => C, External_Name => "msync";
      function C_Munmap (Address : System.Address; Length : Interfaces.C.size_t) return C_Int
        with Import, Convention => C, External_Name => "munmap";
      Prot_Read     : constant C_Int := 1;
      Map_Shared    : constant C_Int := 1;
      Ms_Invalidate : constant C_Int := 2;
      Map_Failed    : constant System.Address :=
        System.Storage_Elements.To_Address (System.Storage_Elements.Integer_Address'Last);
      Descriptor : constant GNAT.OS_Lib.File_Descriptor := Open_Regular (Path, Follow_Links => False, Writing => False);
      Size       : File_Offset;
      Mapped     : System.Address;
      Ignored    : C_Int;
   begin
      if Descriptor = GNAT.OS_Lib.Invalid_FD then
         return;
      end if;
      Size := C_Lseek (C_Int (Descriptor), 0, 2);
      if Size > 0 then
         Mapped := C_Mmap
           (System.Null_Address, Interfaces.C.size_t (Size), Prot_Read, Map_Shared, C_Int (Descriptor), 0);
         if Mapped /= Map_Failed then
            Ignored := C_Msync (Mapped, Interfaces.C.size_t (Size), Ms_Invalidate);
            Ignored := C_Munmap (Mapped, Interfaces.C.size_t (Size));
         end if;
      end if;
      GNAT.OS_Lib.Close (Descriptor);
   end Forget_Cached;

   --  O_EXCL refuses whatever is at Path and follows no link there.
   function Create_New
     (Path      : String;
      Mode      : Natural := 8#644#;
      Encrypted : Boolean := False) return GNAT.OS_Lib.File_Descriptor
   is
      pragma Unreferenced (Encrypted);
      Name   : Interfaces.C.Strings.chars_ptr := Interfaces.C.Strings.Null_Ptr;
      Result : C_Int;
   begin
      if Path = "" or else (for some C of Path => C = ASCII.NUL) then
         return GNAT.OS_Lib.Invalid_FD;
      end if;
      Name := Interfaces.C.Strings.New_String (Path);
      Result := C_Open_Mode (Name, O_Wronly + O_Creat + O_Excl + O_Cloexec, C_Int (Mode mod 8#10000#));
      Interfaces.C.Strings.Free (Name);
      return (if Result < 0 then GNAT.OS_Lib.Invalid_FD else GNAT.OS_Lib.File_Descriptor (Result));
   exception
      when others =>
         if Name /= Interfaces.C.Strings.Null_Ptr then
            Interfaces.C.Strings.Free (Name);
         end if;
         return GNAT.OS_Lib.Invalid_FD;
   end Create_New;

   function Skip_Zeros
     (Descriptor : GNAT.OS_Lib.File_Descriptor;
      Count      : Integer) return Boolean is
     (C_Lseek (C_Int (Descriptor), File_Offset (Count), 1) >= 0);

   function Finish_Sparse (Descriptor : GNAT.OS_Lib.File_Descriptor) return Boolean is
      Position : constant File_Offset := C_Lseek (C_Int (Descriptor), 0, 1);
   begin
      return Position >= 0 and then C_Truncate (C_Int (Descriptor), Position) = 0;
   end Finish_Sparse;
end Hostkit.Regular_Files;
