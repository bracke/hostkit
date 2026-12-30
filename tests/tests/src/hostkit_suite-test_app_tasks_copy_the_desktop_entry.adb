with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Streams.Stream_IO;
with Ada.Strings.Fixed;

with Hostkit.App_Tasks;
with Hostkit.Host;

separate (Hostkit_Suite)
procedure Test_App_Tasks_Copy_The_Desktop_Entry (T : in out AUnit.Test_Cases.Test_Case'Class) is
   pragma Unreferenced (T);

   LF : constant Character := ASCII.LF;

   procedure Write (Path : String; Text : String) is
      File : Ada.Streams.Stream_IO.File_Type;
   begin
      Ada.Streams.Stream_IO.Create (File, Ada.Streams.Stream_IO.Out_File, Path);
      String'Write (Ada.Streams.Stream_IO.Stream (File), Text);
      Ada.Streams.Stream_IO.Close (File);
   end Write;

   function Read (Path : String) return String is
      File : Ada.Streams.Stream_IO.File_Type;
   begin
      Ada.Streams.Stream_IO.Open (File, Ada.Streams.Stream_IO.In_File, Path);
      declare
         Text : String (1 .. Natural (Ada.Streams.Stream_IO.Size (File)));
      begin
         String'Read (Ada.Streams.Stream_IO.Stream (File), Text);
         Ada.Streams.Stream_IO.Close (File);
         return Text;
      end;
   end Read;

   function Has (Text, Part : String) return Boolean is (Ada.Strings.Fixed.Index (Text, Part) > 0);
begin
   if not Hostkit.Host."=" (Hostkit.Host.Current, Hostkit.Host.Linux) then
      Skip ("Test_App_Tasks_Copy_The_Desktop_Entry", "the places go into a desktop entry only on Linux");
      return;
   end if;
   declare
      Root        : constant String := Hostkit.Fs.Create_Temporary_Directory ("hk-app-tasks");
      User_Data   : constant String := Hostkit.Fs.Join (Root, "user");
      System_Data : constant String := Hostkit.Fs.Join (Root, "system");
      User_Apps   : constant String := Hostkit.Fs.Join (User_Data, "applications");
      Copy_Path   : constant String := Hostkit.Fs.Join (User_Apps, "demo.desktop");
      Old_Home    : constant String :=
        (if Ada.Environment_Variables.Exists ("XDG_DATA_HOME") then Ada.Environment_Variables.Value ("XDG_DATA_HOME")
         else "");
      Old_Dirs    : constant String :=
        (if Ada.Environment_Variables.Exists ("XDG_DATA_DIRS") then Ada.Environment_Variables.Value ("XDG_DATA_DIRS")
         else "");
      Desktop     : constant String := "XDG_CURRENT_DESKTOP";
      Old_Desktop : constant String :=
        (if Ada.Environment_Variables.Exists (Desktop) then Ada.Environment_Variables.Value (Desktop) else "");
      use type Hostkit.App_Tasks.Publication;
      Status      : Hostkit.App_Tasks.Publication;
      Places      : Hostkit.App_Tasks.Task_Vectors.Vector;
      Place       : Hostkit.App_Tasks.App_Task;
      Ignored     : Hostkit.Fs.Delete_Tree_Outcome;

      procedure Restore is
      begin
         if Old_Home = "" then
            Ada.Environment_Variables.Clear ("XDG_DATA_HOME");
         else
            Ada.Environment_Variables.Set ("XDG_DATA_HOME", Old_Home);
         end if;
         if Old_Dirs = "" then
            Ada.Environment_Variables.Clear ("XDG_DATA_DIRS");
         else
            Ada.Environment_Variables.Set ("XDG_DATA_DIRS", Old_Dirs);
         end if;
         if Old_Desktop = "" then
            Ada.Environment_Variables.Clear (Desktop);
         else
            Ada.Environment_Variables.Set (Desktop, Old_Desktop);
         end if;
      end Restore;
   begin
      Ada.Directories.Create_Path (Hostkit.Fs.Join (System_Data, "applications"));
      Ada.Environment_Variables.Set ("XDG_DATA_HOME", User_Data);
      Ada.Environment_Variables.Set ("XDG_DATA_DIRS", System_Data);
      Ada.Environment_Variables.Set (Desktop, "ubuntu:GNOME");
      Write (Hostkit.Fs.Join (Hostkit.Fs.Join (System_Data, "applications"), "demo.desktop"),
             "[Desktop Entry]" & LF & "Type=Application" & LF & "Name=Demo" & LF & "Exec=/opt/demo/bin/demo %F" & LF
             & "Actions=new-window;" & LF & LF & "[Desktop Action new-window]" & LF & "Name=New Window" & LF
             & "Name[de]=Neues Fenster" & LF & "Exec=/opt/demo/bin/demo --new-window" & LF);
      Place.Title := To_Unbounded_String ("50% done");
      Place.Arguments.Append (To_Unbounded_String ("/home/a ""b""/50% done"));
      Places.Append (Place);
      Hostkit.App_Tasks.Set (Hostkit.App_Tasks.Task_Vectors.Empty_Vector, "Recent", Places, "demo.desktop");
      declare
         Copy : constant String := Read (Copy_Path);
      begin
         Assert (Has (Copy, "Name=Demo" & LF) and then Has (Copy, "Exec=/opt/demo/bin/demo %F" & LF),
                 "the shipped entry is copied");
         Assert (Has (Copy, "Actions=new-window;recent-1;" & LF) and then Has (Copy, "Name[de]=Neues Fenster"),
                 "its own actions stay, the place follows them");
         Assert (Has (Copy, "[Desktop Action recent-1]" & LF & "Name=50% done" & LF
                       & "Exec=""/opt/demo/bin/demo"" ""/home/a \\""b\\""/50%% done""" & LF),
                 "a place starts the program on it, quoted and with its percent sign doubled");
         Assert (Has (Copy, "TryExec=/opt/demo/bin/demo" & LF) and then Has (Copy, "X-Hostkit-Generated=true" & LF),
                 "the copy names the program and is marked as written here");
      end;
      Hostkit.App_Tasks.Publish (Status, Hostkit.App_Tasks.Task_Vectors.Empty_Vector,
                                 "Locations", Places, "Tracks", Places, "demo.desktop");
      Assert (Status = Hostkit.App_Tasks.Published and then Has (Read (Copy_Path), "recent-2"),
              "both categories published on flat launchers");
      Assert (Has (Read (Copy_Path), "Actions=new-window;recent-1;recent-2;" & LF)
                and then not Has (Read (Copy_Path), "Icon="),
              "without lines on a desktop that draws none, and no icon where none is given");
      Ada.Environment_Variables.Set (Desktop, "KDE");
      Places (1).Icon := To_Unbounded_String ("edit-find");
      Hostkit.App_Tasks.Publish (Status, Hostkit.App_Tasks.Task_Vectors.Empty_Vector,
                                 "Locations", Places, "Tracks", Places, "demo.desktop");
      Assert (Has (Read (Copy_Path), "Actions=new-window;_SEPARATOR_;recent-1;_SEPARATOR_;recent-2;" & LF),
              "KDE's menu has a line before each list");
      Assert (Has (Read (Copy_Path), "[Desktop Action recent-2]" & LF & "Name=50% done" & LF & "Icon=edit-find" & LF),
              "a task given an icon shows it");
      Hostkit.App_Tasks.Publish (Status, Hostkit.App_Tasks.Task_Vectors.Empty_Vector,
                                 "Locations", Hostkit.App_Tasks.Task_Vectors.Empty_Vector, "Tracks", Places,
                                 "demo.desktop");
      Assert (Has (Read (Copy_Path), "Actions=new-window;_SEPARATOR_;recent-1;" & LF),
              "an empty list has no line of its own");
      Hostkit.App_Tasks.Set (Hostkit.App_Tasks.Task_Vectors.Empty_Vector, "Recent",
                             Hostkit.App_Tasks.Task_Vectors.Empty_Vector, "demo.desktop");
      Assert (not Has (Read (Copy_Path), "recent-1"), "written again, the places it no longer has are gone");
      Write (Copy_Path, "[Desktop Entry]" & LF & "Name=Mine" & LF & "Exec=mine" & LF);
      Hostkit.App_Tasks.Set (Hostkit.App_Tasks.Task_Vectors.Empty_Vector, "Recent", Places, "demo.desktop");
      Hostkit.App_Tasks.Publish (Status, Places, "", Hostkit.App_Tasks.Task_Vectors.Empty_Vector,
                                 "", Hostkit.App_Tasks.Task_Vectors.Empty_Vector, "demo.desktop");
      Assert (Status = Hostkit.App_Tasks.Refused, "cannot claim removal from a user-owned entry");
      Assert (Read (Copy_Path) = "[Desktop Entry]" & LF & "Name=Mine" & LF & "Exec=mine" & LF,
              "an entry of the user's own is left alone");
      Restore;
      Ignored := Hostkit.Fs.Delete_Tree_No_Follow (Root);
   exception
      when others =>
         Restore;
         Ignored := Hostkit.Fs.Delete_Tree_No_Follow (Root);
         raise;
   end;
end Test_App_Tasks_Copy_The_Desktop_Entry;
