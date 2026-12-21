--  Starting a program with the administrator's rights, after the host's own
--  prompt for them: what a file manager's Open as Administrator does with
--  itself. Each host asks in its own way, so each has a body of its own.
package Hostkit.Elevation is

   --  Whether this host can start a program with the administrator's
   --  rights: Linux when polkit's pkexec is installed, Windows always (the
   --  User Account Control prompt). macOS starts no program with a window
   --  as the administrator, and a host this crate does not know cannot tell:
   --  False there.
   --
   --  @return True when Launch can work.
   function Available return Boolean;

   --  Start Program with the administrator's rights, asking for them first,
   --  and do not wait for it.
   --
   --  Linux: pkexec, which asks through the desktop's polkit agent, with the
   --  display variables (DISPLAY, WAYLAND_DISPLAY, XAUTHORITY,
   --  XDG_RUNTIME_DIR, XDG_SESSION_TYPE) passed on so the program's window
   --  can show. Windows: ShellExecuteW's runas, the User Account Control
   --  prompt. Elsewhere it refuses.
   --
   --  @param Program The program, a path.
   --  @param Arguments Its arguments.
   --  @return Whether it was handed to the host; a prompt refused later
   --    is not seen here.
   function Launch (Program : String; Arguments : String_Vectors.Vector) return Boolean;

end Hostkit.Elevation;
