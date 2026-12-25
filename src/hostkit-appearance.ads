--  The light or dark appearance the user chose for applications, for an
--  application that follows it.
--
--  Linux: GTK_THEME's dark variant (a name ending in ":dark"), else the
--  freedesktop color scheme gsettings reports (org.gnome.desktop.interface
--  color-scheme, which GNOME and KDE Plasma both keep); Unknown without
--  gsettings. macOS: AppleInterfaceStyle, Dark in dark mode and absent in
--  light. Windows: AppsUseLightTheme. Elsewhere Unknown.
package Hostkit.Appearance is

   --  Unknown: the host cannot tell. No_Preference: the user set none.
   type Scheme is (Unknown, No_Preference, Light, Dark);

   --  The appearance asked for now. It may run a short helper (gsettings on
   --  Linux, at most two seconds), so ask when the answer is needed, not
   --  every frame.
   --
   --  @return The scheme the user prefers.
   function Preferred return Scheme;

end Hostkit.Appearance;
