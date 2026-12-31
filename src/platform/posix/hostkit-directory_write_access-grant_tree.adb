with Hostkit.Descriptors;
with Hostkit.Directory_Listing;
with Hostkit.Entry_Abi;
with Hostkit.File_Identities;
with Hostkit.Posix;

--  Each directory looked up in its parent, held open: openat, and for one
--  whose mode keeps its owner out, fchmodat on the entry itself and openat
--  again.
separate (Hostkit.Directory_Write_Access)
function Grant_Tree (Path : String) return Boolean is
   use type Hostkit.File_Identities.Identity_Field;
   subtype C_Path is Interfaces.C.Strings.chars_ptr;

   Owner_All : constant Interfaces.C.unsigned := 8#700#;
   Most_Deep : constant := 128;
   E_Acces   : constant := 13;

   function C_Openat (Fd : Interfaces.C.int; Name : C_Path; Flags : Interfaces.C.int) return Interfaces.C.int
     with Import, Convention => C, External_Name => "openat";
   function C_Fchmodat
     (Fd : Interfaces.C.int; Name : C_Path; Mode : Interfaces.C.unsigned; Flags : Interfaces.C.int)
      return Interfaces.C.int
     with Import, Convention => C, External_Name => "fchmodat";

   function Volume_Of
     (Item : Hostkit.Descriptors.Descriptor; Volume : out Hostkit.File_Identities.Identity_Field) return Boolean
   is
      Identity : constant Hostkit.File_Identities.Entry_Identity := Hostkit.Descriptors.Identity_Of (Item);
   begin
      Volume := Identity.Volume;
      return Identity.Available;
   end Volume_Of;

   --  Grant the directory Name of Parent, and what is beneath it. Volume is
   --  that of the tree; Depth 0 is the tree itself, which says it.
   function Grant
     (Parent : Hostkit.Descriptors.Descriptor;
      Name   : String;
      Volume : Hostkit.File_Identities.Identity_Field;
      Depth  : Natural) return Boolean
   is
      Parent_Fd : constant Interfaces.C.int := Interfaces.C.int (Hostkit.Descriptors.Native_Value (Parent));
      Flags     : constant Interfaces.C.int :=
        Entry_Abi.O_Directory + Entry_Abi.O_Nofollow + Entry_Abi.O_Cloexec;
      C_Name    : C_Path := Interfaces.C.Strings.New_String (Name);
      Dot       : C_Path;
      Fd        : Interfaces.C.int := C_Openat (Parent_Fd, C_Name, Flags);
      Held      : Hostkit.Descriptors.Descriptor;
      Entries   : Hostkit.Directory_Listing.Entry_Vectors.Vector;
      Own       : Hostkit.File_Identities.Identity_Field;
      Ok        : Boolean;
   begin
      if Fd < 0 and then Hostkit.Posix.Errno = E_Acces
        and then C_Fchmodat (Parent_Fd, C_Name, Owner_All, Entry_Abi.At_Symlink_Nofollow) = 0
      then
         Fd := C_Openat (Parent_Fd, C_Name, Flags);
      end if;
      Interfaces.C.Strings.Free (C_Name);
      Held := Hostkit.Descriptors.From_Native_Value (Long_Long_Integer (Fd));
      if not Hostkit.Descriptors.Is_Valid (Held) then
         return False;
      end if;
      Ok := Depth <= Most_Deep and then Volume_Of (Held, Own) and then (Depth = 0 or else Own = Volume);
      if Ok then
         Dot := Interfaces.C.Strings.New_String (".");
         Ok := C_Fchmodat (Fd, Dot, Owner_All, 0) = 0;
         Interfaces.C.Strings.Free (Dot);
      end if;
      Ok := Ok and then Hostkit.Directory_Listing.List (Held, Entries);
      if Ok then
         for Item of Entries loop
            case Item.Kind is
               when Hostkit.Directory_Listing.Directory =>
                  Ok := Grant (Held, Item.Name, Own, Depth + 1);
               when Hostkit.Directory_Listing.Unknown =>
                  --  The volume does not say what this is. One that is no
                  --  directory cannot be opened as one, and needs nothing.
                  Ok := Grant (Held, Item.Name, Own, Depth + 1);
                  Ok := True;
               when others =>
                  null;
            end case;
            exit when not Ok;
         end loop;
      end if;
      Hostkit.Descriptors.Close (Held);
      return Ok;
   exception
      when others =>
         Hostkit.Descriptors.Close (Held);
         return False;
   end Grant;

   Last  : Natural := Path'Last;
   Slash : Natural := 0;
begin
   while Last > Path'First and then Path (Last) = '/' loop
      Last := Last - 1;
   end loop;
   for Index in Path'First .. Last loop
      if Path (Index) = '/' then
         Slash := Index;
      end if;
   end loop;
   declare
      Name : constant String := Path ((if Slash = 0 then Path'First else Slash + 1) .. Last);
      Up   : constant String :=
        (if Slash = 0 then "." elsif Slash = Path'First then "/" else Path (Path'First .. Slash - 1));
      C_Up : C_Path;
      Fd   : Interfaces.C.int;
      Held : Hostkit.Descriptors.Descriptor;
      Ok   : Boolean;
   begin
      if Name in "" | "." | ".." or else (for some C of Path => C = ASCII.NUL) then
         return False;
      end if;
      C_Up := Interfaces.C.Strings.New_String (Up);
      Fd := C_Open (C_Up, Entry_Abi.O_Directory + Entry_Abi.O_Cloexec);
      Interfaces.C.Strings.Free (C_Up);
      Held := Hostkit.Descriptors.From_Native_Value (Long_Long_Integer (Fd));
      Ok := Hostkit.Descriptors.Is_Valid (Held) and then Grant (Held, Name, 0, 0);
      Hostkit.Descriptors.Close (Held);
      return Ok;
   end;
end Grant_Tree;
