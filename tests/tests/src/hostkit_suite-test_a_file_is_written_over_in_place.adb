with Ada.Streams.Stream_IO;
with GNAT.OS_Lib;

separate (Hostkit_Suite)
procedure Test_A_File_Is_Written_Over_In_Place
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   use type GNAT.OS_Lib.File_Descriptor;
   use type Ada.Streams.Stream_IO.Count;
   Path       : constant String := Ada.Directories.Compose (Scratch, "hk-in-place.txt");
   Folder     : constant String := Ada.Directories.Compose (Scratch, "hk-in-place-folder");
   Zeros      : constant String (1 .. 3) := "000";
   Descriptor : GNAT.OS_Lib.File_Descriptor;
   File       : Ada.Streams.Stream_IO.File_Type;
   Held       : String (1 .. 8);
   Length     : Ada.Streams.Stream_IO.Count;
begin
   Write_File (Path, "secret78");
   Descriptor := Hostkit.Regular_Files.Open_In_Place (Path);
   Assert (Descriptor /= GNAT.OS_Lib.Invalid_FD, "a file there is opened for writing");
   Assert (GNAT.OS_Lib.Write (Descriptor, Zeros'Address, 3) = 3, "and is written to");
   GNAT.OS_Lib.Close (Descriptor);
   Ada.Streams.Stream_IO.Open (File, Ada.Streams.Stream_IO.In_File, Path);
   Length := Ada.Streams.Stream_IO.Size (File);
   String'Read (Ada.Streams.Stream_IO.Stream (File), Held);
   Ada.Streams.Stream_IO.Close (File);
   Assert (Held = "000ret78" and then Length >= 8, "from its first byte on, with the rest kept: " & Held);

   Ada.Directories.Create_Path (Folder);
   Assert (Hostkit.Regular_Files.Open_In_Place (Folder) = GNAT.OS_Lib.Invalid_FD, "a folder is refused");
   Assert
     (Hostkit.Regular_Files.Open_In_Place (Path & ".none") = GNAT.OS_Lib.Invalid_FD
      and then not Ada.Directories.Exists (Path & ".none"),
      "and one not there is not made");
   Ada.Directories.Delete_File (Path);
   Ada.Directories.Delete_Directory (Folder);
end Test_A_File_Is_Written_Over_In_Place;
