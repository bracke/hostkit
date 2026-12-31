separate (Hostkit_Suite)
procedure Test_Grant_Tree
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   use type Hostkit.Fs.Delete_Tree_Outcome;
   use type Hostkit.Host.Kind;
   Root   : constant String := Ada.Directories.Compose (Scratch, "hk-grant-tree");
   Closed : constant String := Ada.Directories.Compose (Root, "closed");
   Inner  : constant String := Ada.Directories.Compose (Closed, "read-only");
   Away   : constant String := Ada.Directories.Compose (Scratch, "hk-grant-tree-away");
   Link   : constant String := Ada.Directories.Compose (Root, "link");
   File   : Ada.Text_IO.File_Type;
begin
   if Hostkit.Host.Current = Hostkit.Host.Windows then
      Assert (not Hostkit.Directory_Write_Access.Grant_Tree (Scratch), "Windows has no owner bits to give back");
      return;
   end if;
   Ada.Directories.Create_Path (Inner);
   Ada.Directories.Create_Path (Away);
   Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Ada.Directories.Compose (Inner, "f"));
   Ada.Text_IO.Close (File);
   Assert (Hostkit.Fs.Create_Link (Away, Link), "the link out of the tree is made");
   Assert (Hostkit.Metadata.Set_Exact_Permissions (Away, 8#500#), "the directory outside is read-only");
   Assert (Hostkit.Metadata.Set_Exact_Permissions (Inner, 8#500#), "the inner directory is read-only");
   Assert (Hostkit.Metadata.Set_Exact_Permissions (Closed, 0), "its parent lets nobody in");

   Assert (not Hostkit.Directory_Write_Access.Grant_Tree (Link), "a link is no tree");
   Assert (not Hostkit.Directory_Write_Access.Grant_Tree (Ada.Directories.Compose (Root, "missing")),
           "what is not there is not granted");
   Assert (Hostkit.Directory_Write_Access.Grant_Tree (Root), "every directory is given back to its owner");
   Assert (not Hostkit.Fs.Is_Owner_Writable (Away), "a directory a link leads to keeps its mode");
   Assert (Hostkit.Fs.Delete_Tree_No_Follow (Root) = Hostkit.Fs.Tree_Deleted, "the tree can be removed");
   Assert (Hostkit.Metadata.Set_Exact_Permissions (Away, 8#700#), "the directory outside is writable again");
   Ada.Directories.Delete_Directory (Away);
end Test_Grant_Tree;
