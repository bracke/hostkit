with Ada.Characters.Handling;
with Ada.Strings.Fixed;

package body Hostkit.Desktop_Commands is

   use Ada.Strings.Unbounded;

   function U (Text : String) return UString renames To_Unbounded_String;

   function File_URI (Path : String) return String is
      Hex    : constant String := "0123456789ABCDEF";
      Result : UString := U ("file://");
   begin
      for Item of Path loop
         if Item in 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' | '.' | '_' | '~' | '/' then
            Append (Result, Item);
         else
            Append
              (Result,
               ['%', Hex (Character'Pos (Item) / 16 + 1), Hex (Character'Pos (Item) mod 16 + 1)]);
         end if;
      end loop;
      return To_String (Result);
   end File_URI;

   function Background (Desktop, Picture : String) return Command_List is

      function GSettings (Schema, Key, Value : String) return String_Vectors.Vector is
        ([U ("gsettings"), U ("set"), U (Schema), U (Key), U (Value)]);

      URI   : constant String := File_URI (Picture);
      First : Positive := Desktop'First;
   begin
      while First <= Desktop'Last loop
         declare
            Colon : constant Natural := Ada.Strings.Fixed.Index (Desktop (First .. Desktop'Last), ":");
            Last  : constant Natural := (if Colon = 0 then Desktop'Last else Colon - 1);
            Name  : constant String := Ada.Characters.Handling.To_Lower (Desktop (First .. Last));
         begin
            if Name = "kde" then
               return [1 => [U ("plasma-apply-wallpaperimage"), U (Picture)]];
            elsif Name in "gnome" | "unity" | "budgie" | "pantheon" then
               return
                 [GSettings ("org.gnome.desktop.background", "picture-uri", URI),
                  GSettings ("org.gnome.desktop.background", "picture-uri-dark", URI)];
            elsif Name in "x-cinnamon" | "cinnamon" then
               return [1 => GSettings ("org.cinnamon.desktop.background", "picture-uri", URI)];
            elsif Name = "mate" then
               return [1 => GSettings ("org.mate.background", "picture-filename", Picture)];
            end if;
            First := Last + 2;
         end;
      end loop;
      return [1 .. 0 => String_Vectors.Empty_Vector];
   end Background;

   function Mac_Background (Picture : String) return Command_List is
     ([1 =>
         [U ("osascript"), U ("-e"), U ("on run argv"),
          U ("-e"), U ("tell application ""System Events"" to set picture of every desktop to (item 1 of argv)"),
          U ("-e"), U ("end run"), U (Picture)]]);

   function Mail (Paths : String_Vectors.Vector) return String_Vectors.Vector is
      Result : String_Vectors.Vector := [U ("xdg-email")];
   begin
      for Path of Paths loop
         Result.Append (U ("--attach"));
         Result.Append (Path);
      end loop;
      return Result;
   end Mail;

   function Mac_Open (Application : String; Paths : String_Vectors.Vector) return String_Vectors.Vector is
      Result : String_Vectors.Vector := [U ("open"), U ("-b"), U (Application)];
   begin
      Result.Append (Paths);
      return Result;
   end Mac_Open;

   function Bluetooth (Program : Bluetooth_Program; Paths : String_Vectors.Vector) return String_Vectors.Vector is
      Result : String_Vectors.Vector :=
        [(case Program is
             when Bluedevil       => U ("bluedevil-sendfile"),
             when Gnome_Bluetooth => U ("bluetooth-sendto"),
             when Blueman         => U ("blueman-sendto"))];
   begin
      for Path of Paths loop
         if Program = Bluedevil then
            Result.Append (U ("--files"));
         end if;
         Result.Append (Path);
      end loop;
      return Result;
   end Bluetooth;

end Hostkit.Desktop_Commands;
