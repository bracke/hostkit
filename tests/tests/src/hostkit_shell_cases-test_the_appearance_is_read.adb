with Ada.Environment_Variables;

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
begin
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
      when others =>
         Assert (Found = Hostkit.Appearance.Unknown, "other hosts cannot tell");
   end case;
end Test_The_Appearance_Is_Read;
