with Ada.Environment_Variables;
with Ada.Strings.Unbounded;
with Ada.Text_IO;

with Hostkit.Fs;

with Hostkit.Appearance;

separate (Hostkit_Shell_Cases)
procedure Test_The_Appearance_Is_Read
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);

   use type Hostkit.Host.Kind;
   use type Hostkit.Appearance.Scheme;

   Had   : constant Boolean := Ada.Environment_Variables.Exists ("GTK_THEME");
   Kept  : constant String := (if Had then Ada.Environment_Variables.Value ("GTK_THEME") else "");
   Found : constant Hostkit.Appearance.Scheme := Hostkit.Appearance.Preferred;
   function Interface_Schema return Boolean is
      Words : Hostkit.String_Vectors.Vector;
   begin
      Words.Append (Ada.Strings.Unbounded.To_Unbounded_String ("list-keys"));
      Words.Append (Ada.Strings.Unbounded.To_Unbounded_String ("org.gnome.desktop.interface"));
      declare
         Outcome : constant Hostkit.Process.Process_Outcome :=
           Hostkit.Process.Run_Captured (Hostkit.Process.Locate ("gsettings"), Words, Timeout_Ms => 2_000);
      begin
         return Outcome.Started and then not Outcome.Timed_Out and then Outcome.Exit_Status = 0;
      end;
   end Interface_Schema;
begin
   case Hostkit.Host.Current is
      when Hostkit.Host.MacOS | Hostkit.Host.Windows =>
         --  Any answer is the user's; reading it twice gives the same.
         Assert (Hostkit.Appearance.Reduced_Motion = Hostkit.Appearance.Reduced_Motion, "reduced motion is read");
      when others =>
         null;
   end case;
   case Hostkit.Host.Current is
      when Hostkit.Host.MacOS =>
         --  Light mode leaves AppleInterfaceStyle out, dark mode sets it.
         Assert (Found in Hostkit.Appearance.Light | Hostkit.Appearance.Dark, "macOS is light or dark");
      when Hostkit.Host.Windows =>
         Assert (Found /= Hostkit.Appearance.No_Preference, "Windows says light or dark, or cannot tell");
      when Hostkit.Host.Linux =>
         Ada.Environment_Variables.Set ("GTK_THEME", "Adwaita:dark");
         Assert (Hostkit.Appearance.Preferred = Hostkit.Appearance.Dark, "a dark GTK theme is dark");
         if Had then
            Ada.Environment_Variables.Set ("GTK_THEME", Kept);
         else
            Ada.Environment_Variables.Clear ("GTK_THEME");
         end if;
         Assert (Hostkit.Appearance.Preferred = Found, "and the answer is the same once it is gone again");
         Assert (Hostkit.Process.Locate ("gsettings") /= "" or else Found = Hostkit.Appearance.Unknown,
                 "without gsettings the host cannot tell");
         declare
            Path    : constant String := Ada.Environment_Variables.Value ("PATH", "");
            Reduced : constant Boolean := Hostkit.Appearance.Reduced_Motion;
         begin
            Assert (Hostkit.Appearance.Reduced_Motion = Reduced, "reduced motion read the same twice");
            --  Without gsettings the host cannot tell, which is no request.
            Ada.Environment_Variables.Set ("PATH", "/nonexistent");
            Assert (not Hostkit.Appearance.Reduced_Motion and then Hostkit.Appearance.Preferred
                      in Hostkit.Appearance.Unknown | Hostkit.Appearance.Dark,
                    "without gsettings: no reduced motion");
            Ada.Environment_Variables.Set ("PATH", Path);
         end;
         --  GSettings' keyfile backend in a folder of its own: what the user
         --  set, without touching their settings. Only where the desktop's
         --  interface schema is installed, as on a desktop.
         if Hostkit.Process.Locate ("gsettings") /= "" and then Interface_Schema then
            declare
               Folder : constant String := Hostkit.Fs.Create_Temporary_Directory ("hostkit-gsettings");
               Config : constant String :=
                 (if Ada.Environment_Variables.Exists ("XDG_CONFIG_HOME")
                  then Ada.Environment_Variables.Value ("XDG_CONFIG_HOME") else "");
               Had_Config : constant Boolean := Ada.Environment_Variables.Exists ("XDG_CONFIG_HOME");
               Backend : constant String :=
                 (if Ada.Environment_Variables.Exists ("GSETTINGS_BACKEND")
                  then Ada.Environment_Variables.Value ("GSETTINGS_BACKEND") else "");
               Had_Backend : constant Boolean := Ada.Environment_Variables.Exists ("GSETTINGS_BACKEND");
               File : Ada.Text_IO.File_Type;
               procedure Write (Animations, Scheme : String) is
               begin
                  Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Folder & "/glib-2.0/settings/keyfile");
                  Ada.Text_IO.Put_Line (File, "[org/gnome/desktop/interface]");
                  Ada.Text_IO.Put_Line (File, "enable-animations=" & Animations);
                  Ada.Text_IO.Put_Line (File, "color-scheme='" & Scheme & "'");
                  Ada.Text_IO.Close (File);
               end Write;
            begin
               Assert (Folder /= "" and then Hostkit.Fs.Create_Directory (Folder & "/glib-2.0")
                       and then Hostkit.Fs.Create_Directory (Folder & "/glib-2.0/settings"), "a settings folder");
               Ada.Environment_Variables.Set ("XDG_CONFIG_HOME", Folder);
               Ada.Environment_Variables.Set ("GSETTINGS_BACKEND", "keyfile");
               Write ("false", "prefer-dark");
               Assert (Hostkit.Appearance.Reduced_Motion, "animations off: reduced motion");
               Assert (Had or else Hostkit.Appearance.Preferred = Hostkit.Appearance.Dark, "prefer-dark is dark");
               Write ("true", "prefer-light");
               Assert (not Hostkit.Appearance.Reduced_Motion, "animations on");
               Assert (Had or else Hostkit.Appearance.Preferred = Hostkit.Appearance.Light, "prefer-light is light");
               if Had_Config then
                  Ada.Environment_Variables.Set ("XDG_CONFIG_HOME", Config);
               else
                  Ada.Environment_Variables.Clear ("XDG_CONFIG_HOME");
               end if;
               if Had_Backend then
                  Ada.Environment_Variables.Set ("GSETTINGS_BACKEND", Backend);
               else
                  Ada.Environment_Variables.Clear ("GSETTINGS_BACKEND");
               end if;
               declare
                  Removed : constant Hostkit.Fs.Delete_Tree_Outcome := Hostkit.Fs.Delete_Tree_No_Follow (Folder)
                    with Unreferenced;
               begin
                  null;
               end;
            end;
         end if;
      when others =>
         Assert (Found = Hostkit.Appearance.Unknown, "other hosts cannot tell");
   end case;
end Test_The_Appearance_Is_Read;
