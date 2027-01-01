separate (Hostkit_Suite)
procedure Test_Private_Mode (T : in out AUnit.Test_Cases.Test_Case'Class) is
   pragma Unreferenced (T);

   Folder  : constant String := Ada.Directories.Compose (Scratch, "hk-private-mode");
   Inside  : constant String := Ada.Directories.Compose (Folder, "inside.txt");
   Outside : constant String := Ada.Directories.Compose (Scratch, "hk-private-mode-copy.txt");

   procedure Write (Path : String) is
      File : Ada.Text_IO.File_Type;
   begin
      Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Path);
      Ada.Text_IO.Put_Line (File, "text");
      Ada.Text_IO.Close (File);
   end Write;

   function Opens (Path : String) return Boolean is
      File : Ada.Text_IO.File_Type;
   begin
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Path);
      Ada.Text_IO.Close (File);
      return True;
   exception
      when Ada.Text_IO.Name_Error | Ada.Text_IO.Use_Error =>
         return False;
   end Opens;

   function Mode_Of (Path : String) return Natural is
      Known : Boolean;
      Mode  : constant Natural := Hostkit.Metadata.File_Permission_Bits (Path, Known);
   begin
      Assert (Known, "the mode of " & Path & " can be read");
      return Mode;
   end Mode_Of;
begin
   Assert (Hostkit.Private_Paths.Ensure_Directory (Folder), "a private folder is made");
   Assert (Mode_Of (Folder) = 8#700#, "a private folder is its owner's alone:" & Mode_Of (Folder)'Image);
   Write (Inside);
   Assert
     ((Mode_Of (Inside) / 64) mod 8 = 6,
      "what a private folder holds is read and written by its owner:" & Mode_Of (Inside)'Image);

   --  Carried to a file elsewhere, that mode leaves the file to its owner.
   Write (Outside);
   Assert (Hostkit.Metadata.Set_Permissions (Outside, Mode_Of (Inside)), "the mode is given to another file");
   Assert (Opens (Outside), "a file given a private file's mode still opens for its owner");

   --  And it can be taken from and given back where the folder handed it down.
   Assert (Hostkit.Metadata.Set_Permissions (Inside, 8#400#), "a private file is made read-only");
   Assert (Mode_Of (Inside) = 8#400#, "a private file made read-only reads so:" & Mode_Of (Inside)'Image);
   Assert (Opens (Inside), "a private file made read-only still opens");
   Assert (Hostkit.Metadata.Set_Permissions (Inside, 8#600#), "a private file is made writable again");
   Assert (Mode_Of (Inside) = 8#600#, "a private file made writable reads so:" & Mode_Of (Inside)'Image);

   Ada.Directories.Delete_File (Inside);
   Ada.Directories.Delete_File (Outside);
   Ada.Directories.Delete_Directory (Folder);
end Test_Private_Mode;
