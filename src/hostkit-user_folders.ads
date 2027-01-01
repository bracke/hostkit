--  @summary The freedesktop user folders' file, read.
--  @description What a desktop calls the user's own folders (Documents,
--  Templates, ...) stands in user-dirs.dirs, a file of shell assignments the
--  xdg-user-dirs program writes in the user's language. Pure: the file's text
--  is the caller's to read, so the rules are tested on every host.
package Hostkit.User_Folders is

   --  The folder Name is assigned in the text of a user-dirs.dirs, with $HOME
   --  at its start filled in. The last assignment wins, as in a shell.
   --
   --  @param Text The file's text.
   --  @param Name The variable, as in "XDG_TEMPLATES_DIR".
   --  @param Home The user's home folder, without a slash at its end.
   --  @return The folder's absolute path without a slash at its end; "" when
   --  it is not assigned, is not absolute, or is the home itself, by which
   --  that file says there is no such folder.
   function Folder_In (Text, Name, Home : String) return String;

end Hostkit.User_Folders;
