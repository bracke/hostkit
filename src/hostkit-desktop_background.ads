--  The picture behind the user's desktop.
--
--  Windows has a call for it. Linux and macOS are asked through the program their desktop ships
--  for it (Hostkit.Desktop_Commands), as a program without a desktop's own libraries can only do.
package Hostkit.Desktop_Background is

   --  Whether Set can work here: a desktop this crate knows, with its program installed.
   --
   --  Windows: True. macOS: osascript is there. Linux: XDG_CURRENT_DESKTOP is one
   --  Desktop_Commands.Background knows and its program is there. Elsewhere: False.
   --
   --  @return True when setting the background is worth offering.
   function Is_Supported return Boolean;

   --  Show a picture as the background of the user's desktop.
   --
   --  Windows: SystemParametersInfoW with SPI_SETDESKWALLPAPER, kept for the next session.
   --  macOS: System Events, through osascript; the host may ask the user first. Linux: the
   --  desktop's program. Elsewhere: False. It waits for the program, ten seconds at most.
   --
   --  @param Picture The picture's absolute path. It must stay there: the desktop reads it again.
   --  @return True when the host, or each of its programs, reported success.
   function Set (Picture : String) return Boolean;

end Hostkit.Desktop_Background;
