with Hostkit.Entry_Abi;
with Hostkit.Posix;
with Interfaces.C;
with Interfaces.C.Strings;
with System;
with Hostkit.Darwin_Symbols;

--  readdir, its d_type the kind: DT_DIR, DT_REG, DT_LNK, DT_UNKNOWN.
package body Hostkit.Directory_Listing is

   use type Interfaces.C.int;
   use type System.Address;

   type Dirent is record
      Inode, Seek_Offset         : Interfaces.C.unsigned_long;
      Record_Length, Name_Length : Interfaces.C.unsigned_short;
      Kind                       : Interfaces.C.unsigned_char;
      Name                       : Interfaces.C.char_array (0 .. 1_023);
   end record with Convention => C;

   function C_Opendir (Name : Interfaces.C.Strings.chars_ptr) return System.Address
     with Import, Convention => C, External_Name => Hostkit.Darwin_Symbols.Opendir;
   function C_Readdir (Directory : System.Address) return System.Address
     with Import, Convention => C, External_Name => Hostkit.Darwin_Symbols.Readdir;
   function C_Closedir (Directory : System.Address) return Interfaces.C.int
     with Import, Convention => C, External_Name => "closedir";

   function C_Fdopendir (Fd : Interfaces.C.int) return System.Address
     with Import, Convention => C, External_Name => Hostkit.Darwin_Symbols.Fdopendir;
   function C_Openat
     (Fd : Interfaces.C.int; Name : Interfaces.C.Strings.chars_ptr; Flags : Interfaces.C.int) return Interfaces.C.int
     with Import, Convention => C, External_Name => "openat";
   function C_Close (Fd : Interfaces.C.int) return Interfaces.C.int
     with Import, Convention => C, External_Name => "close";

   --  Read the directory stream Handle to its end and close it; False for a
   --  null one, and when a read fails part-way.
   function Read_And_Close (Handle : System.Address; Entries : out Entry_Vectors.Vector) return Boolean is
      Ignored : Interfaces.C.int;

      --  Keep one entry the read hands over; . and .. are left out.
      function Visit (Pointer : System.Address) return Boolean is
         Item : Dirent with Import, Address => Pointer;
         Name : constant String := Interfaces.C.To_Ada (Item.Name);
         Kind : constant Entry_Kind :=
           (case Item.Kind is
              when 4 => Directory,
              when 8 => Regular_File,
              when 10 => Symbolic_Link,
              when 0 => Unknown,
              when others => Other);
      begin
         if Name /= "." and then Name /= ".." then
            Entries.Append (Listed_Entry'(Length => Name'Length, Kind => Kind, Name => Name));
         end if;
         return True;
      end Visit;

      --  The whole directory, or False when a read fails part-way.
      function Read_All is new Hostkit.Posix.Read_Directory (C_Readdir, Visit);
   begin
      Entries.Clear;
      if Handle = System.Null_Address then
         return False;
      end if;
      if not Read_All (Handle) then
         Ignored := C_Closedir (Handle);
         Entries.Clear;
         return False;
      end if;
      Ignored := C_Closedir (Handle);
      return True;
   exception
      when others =>
         Ignored := C_Closedir (Handle);
         return False;
   end Read_And_Close;

   function List (Path : String; Entries : out Entry_Vectors.Vector) return Boolean is
      C_Name : Interfaces.C.Strings.chars_ptr := Interfaces.C.Strings.New_String (Path);
      Handle : constant System.Address := C_Opendir (C_Name);
   begin
      Interfaces.C.Strings.Free (C_Name);
      return Read_And_Close (Handle, Entries);
   end List;

   --  A descriptor of its own, opened at ".": closing the stream closes the
   --  descriptor it was given, and the position is the stream's alone.
   function List (Folder : Hostkit.Descriptors.Descriptor; Entries : out Entry_Vectors.Vector) return Boolean is
      Dot     : Interfaces.C.Strings.chars_ptr;
      Fd      : Interfaces.C.int;
      Handle  : System.Address;
      Ignored : Interfaces.C.int;
   begin
      Entries.Clear;
      if not Hostkit.Descriptors.Is_Valid (Folder) then
         return False;
      end if;
      Dot := Interfaces.C.Strings.New_String (".");
      Fd := C_Openat
        (Interfaces.C.int (Hostkit.Descriptors.Native_Value (Folder)), Dot,
         Hostkit.Entry_Abi.O_Directory + Hostkit.Entry_Abi.O_Cloexec);
      Interfaces.C.Strings.Free (Dot);
      if Fd < 0 then
         return False;
      end if;
      Handle := C_Fdopendir (Fd);
      if Handle = System.Null_Address then
         Ignored := C_Close (Fd);
         return False;
      end if;
      return Read_And_Close (Handle, Entries);
   end List;

end Hostkit.Directory_Listing;
