separate (Hostkit_Suite)
procedure Test_Private_Paths (T : in out AUnit.Test_Cases.Test_Case'Class) is
   pragma Unreferenced (T);
   use type GNAT.OS_Lib.File_Descriptor;
   use type Hostkit.Private_Paths.Create_Outcome;

   Directory : constant String :=
     Ada.Directories.Compose (Scratch, "hk-private-paths-dir");
   File_Path : constant String :=
     Ada.Directories.Compose (Scratch, "hk-private-paths-file");
   Descriptor : GNAT.OS_Lib.File_Descriptor := GNAT.OS_Lib.Invalid_FD;
   Available : Boolean;
   Mode : Natural;
begin
   Delete_Tree_If_Present (Directory);
   if Ada.Directories.Exists (File_Path) then
      Ada.Directories.Delete_File (File_Path);
   end if;

   Assert
     (Hostkit.Private_Paths.Create_Directory (Directory)
        = Hostkit.Private_Paths.Created,
      "an owner-only directory is created");
   Assert
     (Hostkit.Private_Paths.Create_Directory (Directory)
        = Hostkit.Private_Paths.Already_Exists,
      "a directory creation collision is reported separately");
   Assert
     (Hostkit.Private_Paths.Ensure_Directory (Directory),
      "an existing owned directory can be hardened");

   --  One made without its access said, as any program makes a folder: an
   --  elevated process's is Administrators' until it is hardened. Also below
   --  a private folder, whose access it takes.
   Delete_Tree_If_Present (Directory);
   Ada.Directories.Create_Directory (Directory);
   for Place of Hostkit.String_Vectors.Vector'
     [Ada.Strings.Unbounded.To_Unbounded_String (Directory),
      Ada.Strings.Unbounded.To_Unbounded_String
        (Hostkit.Fs.Create_Temporary_Directory ("hk-private-parent"))]
   loop
      declare
         Parent : constant String := Ada.Strings.Unbounded.To_String (Place);
         Folder : constant String := Parent & "/ordinary";
      begin
         Ada.Directories.Create_Directory (Folder);
         Ada.Directories.Create_Directory (Folder & "/inner");
         Available := Hostkit.Private_Paths.Ensure_Directory (Folder);
         Assert (Available, "an ordinary folder in " & Parent & " is hardened, errno" & GNAT.OS_Lib.Errno'Image);
         Assert (Hostkit.Metadata.Private_To_Current_User (Folder), "it is private: " & Folder);
         Ada.Directories.Create_Directory (Folder & "/inner/later");
         Assert (Ada.Directories.Exists (Folder & "/inner/later"), "its user still works in " & Folder);
         Ada.Directories.Delete_Tree (Parent);
      end;
   end loop;
   Assert (Hostkit.Private_Paths.Ensure_Directory (Directory), "a missing folder is made, private");

   Descriptor := GNAT.OS_Lib.Create_New_File (File_Path, GNAT.OS_Lib.Binary);
   Assert (Descriptor /= GNAT.OS_Lib.Invalid_FD, "the file fixture is open");
   Assert
     (Hostkit.Private_Paths.Restrict_Open_File (Integer (Descriptor)),
      "an open regular file is restricted to its owner");
   GNAT.OS_Lib.Close (Descriptor);
   Descriptor := GNAT.OS_Lib.Invalid_FD;

   --  One rule on every host, elevated or not: what Private_Paths makes
   --  private, Private_To_Current_User calls private.
   Assert
     (Hostkit.Metadata.Private_To_Current_User (File_Path),
      "a restricted file is this user's alone");
   Assert
     (Hostkit.Metadata.Private_To_Current_User (Directory),
      "so is a hardened directory");

   --  Private is not shut: its user reads, renames and deletes it, also
   --  where an elevated process made it and it changed hands.
   Descriptor := GNAT.OS_Lib.Open_Read_Write (File_Path, GNAT.OS_Lib.Binary);
   Assert (Descriptor /= GNAT.OS_Lib.Invalid_FD, "a restricted file opens for its user");
   GNAT.OS_Lib.Close (Descriptor);
   Descriptor := GNAT.OS_Lib.Invalid_FD;
   GNAT.OS_Lib.Rename_File (File_Path, File_Path & ".moved", Available);
   Assert (Available, "a restricted file is renamed by its user");
   GNAT.OS_Lib.Rename_File (File_Path & ".moved", File_Path, Available);
   Assert (Available, "a restricted file is renamed back");

   if Hostkit.Metadata.Permissions_Supported
     and then Hostkit.Metadata.Mode_Bits_Are_Native
   then
      Mode := Hostkit.Metadata.File_Permission_Bits (File_Path, Available);
      Assert (Available and then Mode = 8#600#, "the file mode is owner-only");
      Mode := Hostkit.Metadata.File_Permission_Bits (Directory, Available);
      Assert
        (Available and then Mode = 8#700#,
         "the directory mode is owner-only and traversable");
   end if;

   Ada.Directories.Delete_File (File_Path);
   Delete_Tree_If_Present (Directory);
exception
   when others =>
      if Descriptor /= GNAT.OS_Lib.Invalid_FD then
         GNAT.OS_Lib.Close (Descriptor);
      end if;
      if Ada.Directories.Exists (File_Path) then
         Ada.Directories.Delete_File (File_Path);
      end if;
      Delete_Tree_If_Present (Directory);
      raise;
end Test_Private_Paths;
