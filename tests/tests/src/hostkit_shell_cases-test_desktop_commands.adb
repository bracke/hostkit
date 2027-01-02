with Hostkit.Desktop_Commands;
separate (Hostkit_Shell_Cases)
procedure Test_Desktop_Commands
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   use Ada.Strings.Unbounded;
   package Desktop renames Hostkit.Desktop_Commands;

   --  A command's words with "|" between them.
   function Joined (Command : Hostkit.String_Vectors.Vector) return String is
      Result : Unbounded_String;
   begin
      for Word of Command loop
         Append (Result, (if Length (Result) = 0 then "" else "|") & To_String (Word));
      end loop;
      return To_String (Result);
   end Joined;

   function Background (Name : String) return String is
      Result : Unbounded_String;
   begin
      for Command of Desktop.Background (Name, "/a b.png") loop
         Append (Result, Joined (Command) & ";");
      end loop;
      return To_String (Result);
   end Background;

   Paths : constant Hostkit.String_Vectors.Vector :=
     [To_Unbounded_String ("/a b.txt"), To_Unbounded_String ("/c.txt")];
begin
   Assert (Desktop.File_URI ("/a b%#?.png") = "file:///a%20b%25%23%3F.png", "a URI escapes what would end it");
   Assert (Desktop.File_URI ("/" & Character'Val (16#C3#) & Character'Val (16#A9#)) = "file:///%C3%A9",
           "and each byte of a letter beyond ASCII");
   Assert (Background ("KDE") = "plasma-apply-wallpaperimage|/a b.png;", "KDE has a program for it");
   Assert (Background ("ubuntu:GNOME")
             = "gsettings|set|org.gnome.desktop.background|picture-uri|file:///a%20b.png;"
               & "gsettings|set|org.gnome.desktop.background|picture-uri-dark|file:///a%20b.png;",
           "the first known desktop counts, and GNOME has a picture for each style");
   Assert (Background ("X-Cinnamon") = "gsettings|set|org.cinnamon.desktop.background|picture-uri|file:///a%20b.png;",
           "Cinnamon takes a URI");
   Assert (Background ("MATE") = "gsettings|set|org.mate.background|picture-filename|/a b.png;", "MATE takes a path");
   Assert (Background ("XFCE") = "" and then Background ("") = "", "an unknown desktop has none");
   Assert (Joined (Desktop.Mail (Paths)) = "xdg-email|--attach|/a b.txt|--attach|/c.txt", "each file is attached");
   Assert (Joined (Desktop.Bluetooth (Desktop.Bluedevil, Paths))
             = "bluedevil-sendfile|--files|/a b.txt|--files|/c.txt", "KDE's takes each file by an option");
   Assert (Joined (Desktop.Bluetooth (Desktop.Blueman, Paths)) = "blueman-sendto|/a b.txt|/c.txt", "the others do not");
   Assert (Joined (Desktop.Mac_Open ("com.apple.mail", Paths)) = "open|-b|com.apple.mail|/a b.txt|/c.txt",
           "macOS hands files to an application");
   Assert (Desktop.Mac_Background ("/a b.png") (1).Last_Element = To_Unbounded_String ("/a b.png"),
           "the path is an argument of the script, not part of it");
end Test_Desktop_Commands;
