with Hostkit.User_Folders;
separate (Hostkit_Suite)
--  Where the user's templates are: what user-dirs.dirs says, read by the
--  rules its shell assignments have, and the host's own answer.
procedure Test_Templates_Directory
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);

   procedure Says (Line, Expected, Because : String) is
      Found : constant String :=
        Hostkit.User_Folders.Folder_In
          ("# made by xdg-user-dirs" & ASCII.LF & "XDG_DESKTOP_DIR=""$HOME/Desktop""" & ASCII.LF & Line,
           "XDG_TEMPLATES_DIR", "/home/someone");
   begin
      Assert (Found = Expected, Because & ", got '" & Found & "'");
   end Says;

   Folder : constant String := Hostkit.Fs.Templates_Directory;
begin
   Says ("XDG_TEMPLATES_DIR=""$HOME/Vorlagen""" & ASCII.LF, "/home/someone/Vorlagen", "the desktop's name for it");
   Says ("XDG_TEMPLATES_DIR=""$HOME/Vorlagen/""", "/home/someone/Vorlagen", "a slash at its end is taken off");
   Says ("XDG_TEMPLATES_DIR=""/srv/a \""b\"" \$c""", "/srv/a ""b"" $c", "what a backslash escapes stands for itself");
   Says ("XDG_TEMPLATES_DIR=""$HOME""", "", "the home itself is no templates folder");
   Says ("XDG_TEMPLATES_DIR=""$HOME/""", "", "with a slash too");
   Says ("XDG_TEMPLATES_DIR=""$HOMER/x""", "", "another variable is not the home");
   Says ("XDG_TEMPLATES_DIR=""Vorlagen""", "", "a path from nowhere is none");
   Says ("#XDG_TEMPLATES_DIR=""$HOME/x""", "", "a comment assigns nothing");
   Says ("XDG_TEMPLATES_DIR=""$HOME/a""" & ASCII.LF & "XDG_TEMPLATES_DIR=""$HOME/b""", "/home/someone/b",
         "the last assignment wins");
   Says ("", "", "nothing assigned is none");

   Assert
     ((Folder = "") or else Hostkit.Host.Current /= Hostkit.Host.Unsupported,
      "a host with no answer says so, got '" & Folder & "'");
   if Hostkit.Host.Current in Hostkit.Host.Windows | Hostkit.Host.MacOS then
      Assert (Folder /= "", "this host names a templates folder");
   end if;

   --  The downloads folder the same way, under its own name.
   Assert (Hostkit.User_Folders.Folder_In ("XDG_DOWNLOAD_DIR=""$HOME/Downloads""" & ASCII.LF, "XDG_DOWNLOAD_DIR",
                                           "/home/someone") = "/home/someone/Downloads",
           "the downloads folder is found by its own name");
   declare
      Downloads : constant String := Hostkit.Fs.Downloads_Directory;
   begin
      Assert ((Downloads = "")
              = (Hostkit.Host.Current = Hostkit.Host.Unsupported or else Hostkit.Fs.Home_Directory = ""),
              "a host with a home names a downloads folder, got '" & Downloads & "'");
      Assert (Downloads = "" or else Downloads /= Folder, "downloads and templates are different folders");
   end;
end Test_Templates_Directory;
