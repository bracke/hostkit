with GNAT.OS_Lib;

separate (Hostkit_Suite)
procedure Test_A_Forgotten_File_Is_Read_Again
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   use type GNAT.OS_Lib.File_Descriptor;
   Path       : constant String := Ada.Directories.Compose (Scratch, "hk-forgotten.txt");
   Supported  : Boolean;
   Descriptor : GNAT.OS_Lib.File_Descriptor;
   Held       : String (1 .. 16) := [others => ' '];
   Read       : Integer;
begin
   Write_File (Path, "as it was");
   Hostkit.Regular_Files.Forget_Cached (Path);
   Descriptor := Hostkit.Regular_Files.Open_Read (Path, Follow_Links => False, Supported => Supported);
   Assert (Descriptor /= GNAT.OS_Lib.Invalid_FD, "it is there to read");
   Read := GNAT.OS_Lib.Read (Descriptor, Held'Address, Held'Length);
   GNAT.OS_Lib.Close (Descriptor);
   Assert (Read >= 9 and then Held (1 .. 9) = "as it was", "and holds what was written: " & Held);

   --  Nothing there, or no file: nothing happens.
   Ada.Directories.Delete_File (Path);
   Hostkit.Regular_Files.Forget_Cached (Path);
   Hostkit.Regular_Files.Forget_Cached (Scratch);
   Assert (not Ada.Directories.Exists (Path), "one not there is not made");
end Test_A_Forgotten_File_Is_Read_Again;
