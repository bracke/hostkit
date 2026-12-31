with Hostkit.Entry_Abi;
with Interfaces.C;
with Interfaces.C.Strings;

--  openat, linkat and unlinkat in the descriptor held.
package body Hostkit.Held_Entries is
   use Hostkit.Descriptors;
   use Hostkit.Entry_Abi;
   use type Interfaces.C.int;
   use type Interfaces.C.unsigned_short;

   subtype C_Int is Interfaces.C.int;
   subtype C_Path is Interfaces.C.Strings.chars_ptr;

   Type_Mask       : constant Interfaces.C.unsigned_short := 8#170000#;
   Directory_Type  : constant Interfaces.C.unsigned_short := 8#040000#;
   Regular_Type    : constant Interfaces.C.unsigned_short := 8#100000#;

   function C_Open (Path : C_Path; Flags : C_Int) return C_Int
     with Import, Convention => C, External_Name => "open";
   function C_Openat (Fd : C_Int; Name : C_Path; Flags : C_Int) return C_Int
     with Import, Convention => C, External_Name => "openat";
   --  openat with its mode, passed as the variadic argument it is.
   function C_Openat_Mode (Fd : C_Int; Name : C_Path; Flags : C_Int; Mode : Interfaces.C.unsigned) return C_Int
     with Import, Convention => C_Variadic_3, External_Name => "openat";
   function C_Linkat (From_Fd : C_Int; From : C_Path; To_Fd : C_Int; To : C_Path; Flags : C_Int) return C_Int
     with Import, Convention => C, External_Name => "linkat";
   function C_Unlinkat (Fd : C_Int; Name : C_Path; Flags : C_Int) return C_Int
     with Import, Convention => C, External_Name => "unlinkat";

   function Fd_Of (Item : Descriptor) return C_Int is (C_Int (Native_Value (Item)));

   function Is_Entry_Name (Name : String) return Boolean is
     (Name not in "" | "." | ".." and then (for all C of Name => C not in '/' | ASCII.NUL));

   --  Take a descriptor just opened (negative: the open failed) and say what
   --  it is; closed again when the host cannot.
   function Taken (Fd : C_Int; Item : out Descriptor; Kind : out Entry_Kind) return Boolean is
      Mode : Interfaces.C.unsigned_short;
   begin
      Kind := Other_Entry;
      Item := From_Native_Value (Long_Long_Integer (Fd));
      if not Is_Valid (Item) then
         return False;
      elsif not Mode_Of (Fd, Mode) then
         Close (Item);
         return False;
      end if;
      Kind := (case Mode and Type_Mask is
                  when Directory_Type => Directory,
                  when Regular_Type   => Regular_File,
                  when others         => Other_Entry);
      return True;
   end Taken;

   function Open
     (Path : String;
      Item : out Hostkit.Descriptors.Descriptor;
      Kind : out Entry_Kind) return Boolean
   is
      Name : C_Path;
      Fd   : C_Int := -1;
   begin
      if Path /= "" and then (for all C of Path => C /= ASCII.NUL) then
         Name := Interfaces.C.Strings.New_String (Path);
         Fd := C_Open (Name, O_Nonblock + O_Nofollow + O_Cloexec);
         Interfaces.C.Strings.Free (Name);
      end if;
      return Taken (Fd, Item, Kind);
   end Open;

   function Open_In
     (Folder : Hostkit.Descriptors.Descriptor;
      Name   : String;
      Item   : out Hostkit.Descriptors.Descriptor;
      Kind   : out Entry_Kind) return Boolean
   is
      C_Name : C_Path;
      Fd     : C_Int := -1;
   begin
      if Is_Valid (Folder) and then Is_Entry_Name (Name) then
         C_Name := Interfaces.C.Strings.New_String (Name);
         Fd := C_Openat (Fd_Of (Folder), C_Name, O_Nonblock + O_Nofollow + O_Cloexec);
         Interfaces.C.Strings.Free (C_Name);
      end if;
      return Taken (Fd, Item, Kind);
   end Open_In;

   function Create_In
     (Folder : Hostkit.Descriptors.Descriptor;
      Name   : String;
      Item   : out Hostkit.Descriptors.Descriptor) return Boolean
   is
      C_Name : C_Path;
      Fd     : C_Int := -1;
   begin
      if Is_Valid (Folder) and then Is_Entry_Name (Name) then
         C_Name := Interfaces.C.Strings.New_String (Name);
         Fd := C_Openat_Mode (Fd_Of (Folder), C_Name, O_Wronly + O_Creat + O_Excl + O_Cloexec, 8#644#);
         Interfaces.C.Strings.Free (C_Name);
      end if;
      Item := From_Native_Value (Long_Long_Integer (Fd));
      return Is_Valid (Item);
   end Create_In;

   function Move_In
     (Folder : Hostkit.Descriptors.Descriptor;
      From   : String;
      To     : String) return Boolean
   is
      C_From, C_To : C_Path;
      Done         : Boolean;
      Ignored      : C_Int;
   begin
      if not Is_Valid (Folder) or else not Is_Entry_Name (From) or else not Is_Entry_Name (To) then
         return False;
      end if;
      C_From := Interfaces.C.Strings.New_String (From);
      C_To := Interfaces.C.Strings.New_String (To);
      Done := C_Linkat (Fd_Of (Folder), C_From, Fd_Of (Folder), C_To, 0) = 0;
      if Done and then C_Unlinkat (Fd_Of (Folder), C_From, 0) /= 0 then
         Ignored := C_Unlinkat (Fd_Of (Folder), C_To, 0);
         Done := False;
      end if;
      Interfaces.C.Strings.Free (C_From);
      Interfaces.C.Strings.Free (C_To);
      return Done;
   end Move_In;

   function Delete_In
     (Folder : Hostkit.Descriptors.Descriptor;
      Name   : String) return Boolean
   is
      C_Name : C_Path;
      Done   : Boolean;
   begin
      if not Is_Valid (Folder) or else not Is_Entry_Name (Name) then
         return False;
      end if;
      C_Name := Interfaces.C.Strings.New_String (Name);
      Done := C_Unlinkat (Fd_Of (Folder), C_Name, 0) = 0;
      Interfaces.C.Strings.Free (C_Name);
      return Done;
   end Delete_In;

end Hostkit.Held_Entries;
