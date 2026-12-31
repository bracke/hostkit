with Hostkit.Held_Entries;

separate (Hostkit_Suite)
procedure Test_Held_Entries
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   use Hostkit.Held_Entries;
   use type Ada.Streams.Stream_Element_Array;
   use type Ada.Streams.Stream_Element_Offset;
   use type Hostkit.Descriptors.Transfer_Outcome;
   use type Hostkit.Fs.Delete_Tree_Outcome;

   Root    : constant String := Ada.Directories.Compose (Scratch, "hk-held-entries");
   Folder  : constant String := Ada.Directories.Compose (Root, "folder");
   Sub     : constant String := Ada.Directories.Compose (Folder, "sub");
   Outside : constant String := Ada.Directories.Compose (Root, "outside");
   Link    : constant String := Ada.Directories.Compose (Folder, "link");
   Text    : constant Ada.Streams.Stream_Element_Array (1 .. 4) := [104, 101, 108, 100];

   type Name_List is array (Positive range <>) of Unbounded_String;
   No_Names : constant Name_List :=
     [To_Unbounded_String (""), To_Unbounded_String ("."), To_Unbounded_String (".."),
      To_Unbounded_String ("sub/x"), To_Unbounded_String ("../outside")];

   Leftover   : constant Hostkit.Fs.Delete_Tree_Outcome := Hostkit.Fs.Delete_Tree_No_Follow (Root);
   Held, Item : Hostkit.Descriptors.Descriptor;
   Kind       : Entry_Kind;

   function Lists (Name : String) return Boolean is
      Entries : Hostkit.Directory_Listing.Entry_Vectors.Vector;
   begin
      return Hostkit.Directory_Listing.List (Held, Entries)
        and then (for some Found of Entries => Found.Name = Name);
   end Lists;

   function Holds_Text (Name : String) return Boolean is
      Buffer : Ada.Streams.Stream_Element_Array (1 .. 16);
      Last   : Ada.Streams.Stream_Element_Offset := 0;
      Ok     : Boolean;
   begin
      Ok := Open_In (Held, Name, Item, Kind) and then Kind = Regular_File
        and then Hostkit.Descriptors.Read (Item, Buffer, Last) = Hostkit.Descriptors.Transfer_Ok;
      Hostkit.Descriptors.Close (Item);
      return Ok and then Buffer (1 .. Last) = Text;
   end Holds_Text;
begin
   Assert (Leftover in Hostkit.Fs.Tree_Deleted | Hostkit.Fs.Tree_Delete_Failed, "a tree left behind can be removed");
   Ada.Directories.Create_Path (Sub);
   Ada.Directories.Create_Path (Outside);

   Assert (not Open (Ada.Directories.Compose (Root, "missing"), Item, Kind), "what is not there is not opened");
   Assert (Open (Folder, Held, Kind) and then Kind = Directory, "a directory is held and known as one");

   declare
      Last    : Ada.Streams.Stream_Element_Offset;
      Written : Hostkit.Descriptors.Transfer_Outcome;
   begin
      Assert (Create_In (Held, "new", Item), "a file is created in the directory held");
      Written := Hostkit.Descriptors.Write (Item, Text, Last);
      Assert (Written = Hostkit.Descriptors.Transfer_Ok and then Last = Text'Last,
              "the file created is open for writing");
      Assert (Hostkit.Descriptors.Close (Item), "the file created is closed");
   end;
   Assert (not Create_In (Held, "new", Item), "a file already there is not created again");
   Assert (Holds_Text ("new"), "the file is read back through the directory held");
   Assert (Open_In (Held, "sub", Item, Kind) and then Kind = Directory, "a directory in it is known as one");
   Hostkit.Descriptors.Close (Item);

   Assert (Move_In (Held, "new", "kept"), "a file is given another name");
   Assert (Holds_Text ("kept") and then not Lists ("new"), "the file has the new name alone");
   Assert (Create_In (Held, "other", Item), "a second file is created");
   Hostkit.Descriptors.Close (Item);
   Assert (not Move_In (Held, "other", "kept"), "a rename replaces nothing");
   Assert (Holds_Text ("kept") and then Lists ("other"), "a refused rename changes nothing");
   Assert (Delete_In (Held, "other") and then not Lists ("other"), "a file is removed");
   Assert (not Delete_In (Held, "other"), "what is gone is not removed again");
   Assert (not Delete_In (Held, "sub") and then Lists ("sub"), "a directory is not removed as a file");
   Assert (Lists ("kept"), "a directory held can be listed again");

   for Name of No_Names loop
      Assert (not Open_In (Held, To_String (Name), Item, Kind), "no entry's name is refused: " & To_String (Name));
      Assert (not Create_In (Held, To_String (Name), Item), "nothing is created as " & To_String (Name));
      Assert (not Delete_In (Held, To_String (Name)), "nothing is removed as " & To_String (Name));
   end loop;

   if Hostkit.Fs.Create_Link (Outside, Link) then
      Assert (not Open_In (Held, "link", Item, Kind), "a link in the directory held is refused");
      Assert (not Open (Link, Item, Kind), "a link at the path is refused");
      Assert (not Create_In (Held, "link", Item), "a link's name is taken");
      Assert (Delete_In (Held, "link") and then Ada.Directories.Exists (Outside), "the link goes, its target stays");
   else
      Links_Refused ("Held_Entries, a link in the directory held");
   end if;

   --  The directory moved away and another put in its place: the one held is
   --  still the one opened. Windows refuses the move while it is held.
   if Hostkit.Fs.Move_No_Replace (Folder, Ada.Directories.Compose (Root, "away")) then
      Ada.Directories.Create_Path (Folder);
      Assert (Holds_Text ("kept"), "the directory held stays the one opened");
   else
      Assert (Hostkit.Host."=" (Hostkit.Host.Current, Hostkit.Host.Windows),
              "only Windows keeps a held directory from moving");
      Assert (Holds_Text ("kept"), "the directory held is where it was");
   end if;
   Hostkit.Descriptors.Close (Held);
   Assert (not Open_In (Held, "kept", Item, Kind), "a closed directory holds nothing");
   Assert (Hostkit.Fs.Delete_Tree_No_Follow (Root) = Hostkit.Fs.Tree_Deleted, "nothing is left held");
end Test_Held_Entries;
