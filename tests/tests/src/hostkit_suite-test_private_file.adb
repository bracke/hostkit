separate (Hostkit_Suite)
procedure Test_Private_File
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   use type Hostkit.Private_Paths.Create_Outcome;
   Path    : constant String := Ada.Directories.Compose (Scratch, "hk-private-file");
   Missing : constant String := Ada.Directories.Compose (Ada.Directories.Compose (Scratch, "hk-no-folder"), "f");
   Item    : Hostkit.Descriptors.Descriptor;
begin
   if Ada.Directories.Exists (Path) then
      Ada.Directories.Delete_File (Path);
   end if;
   Assert (Hostkit.Private_Paths.Create_File (Path, Item) = Hostkit.Private_Paths.Created, "the file is created");
   Assert (Hostkit.Descriptors.Is_Valid (Item), "the file created is open");
   Hostkit.Descriptors.Close (Item);
   Assert (Hostkit.Metadata.Private_To_Current_User (Path), "the file is its owner's alone");
   Assert (Hostkit.Private_Paths.Create_File (Path, Item) = Hostkit.Private_Paths.Already_Exists,
           "a file already there is said to be there");
   Assert (not Hostkit.Descriptors.Is_Valid (Item), "nothing is open after a refusal");
   Assert (Hostkit.Private_Paths.Create_File (Missing, Item) = Hostkit.Private_Paths.Create_Error,
           "a file in no folder is an error");
   Assert (not Hostkit.Descriptors.Is_Valid (Item), "nothing is open after an error");
   Ada.Directories.Delete_File (Path);
end Test_Private_File;
