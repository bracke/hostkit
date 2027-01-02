--  The command lines by which Linux desktops and macOS are asked for what has no call of its
--  own: worked out here apart from running them, so every host can check them.
package Hostkit.Desktop_Commands is

   --  One program to run: its name, then its arguments.
   type Command_List is array (Positive range <>) of String_Vectors.Vector;

   --  What sets the background picture of a Linux desktop:
   --  - KDE: plasma-apply-wallpaperimage.
   --  - GNOME, Unity, Budgie and Pantheon: gsettings on org.gnome.desktop.background, for the
   --    light and for the dark style.
   --  - Cinnamon and MATE: gsettings on their own schemas.
   --
   --  @param Desktop XDG_CURRENT_DESKTOP: names apart by ":", the first known one counts.
   --  @param Picture The picture's absolute path.
   --  @return The programs to run in order; none for a desktop not known here -- XFCE among
   --    them, which keeps a setting of its own for each screen and workspace.
   function Background (Desktop, Picture : String) return Command_List;

   --  What sets the background picture on macOS: osascript, with the path as an argument of the
   --  script, so nothing in it is read as script.
   --
   --  @param Picture The picture's absolute path.
   --  @return The program to run.
   function Mac_Background (Picture : String) return Command_List;

   --  @param Paths The files' absolute paths.
   --  @return xdg-email with each file attached.
   function Mail (Paths : String_Vectors.Vector) return String_Vectors.Vector;

   --  @param Application The bundle identifier of a macOS application.
   --  @param Paths The files' absolute paths.
   --  @return open, handing the files to it.
   function Mac_Open (Application : String; Paths : String_Vectors.Vector) return String_Vectors.Vector;

   --  The programs that send files by Bluetooth on Linux, KDE's, GNOME's and Blueman's.
   type Bluetooth_Program is (Bluedevil, Gnome_Bluetooth, Blueman);

   --  @param Program Which of them.
   --  @param Paths The files' absolute paths.
   --  @return It, with the files to send.
   function Bluetooth (Program : Bluetooth_Program; Paths : String_Vectors.Vector) return String_Vectors.Vector;

   --  An absolute path as a file URI: every byte but letters, digits, "-", ".", "_", "~" and
   --  "/" as %XX.
   --
   --  @param Path The path.
   --  @return file:// and the escaped path.
   function File_URI (Path : String) return String;

end Hostkit.Desktop_Commands;
