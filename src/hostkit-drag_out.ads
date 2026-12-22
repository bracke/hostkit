with System;

--  Dragging files out of a window into another program, as a file manager
--  does: the other program gets the files' paths and copies or moves them
--  itself. The window library (GLFW) receives drops but starts none, and
--  each host has a drag protocol of its own, so each has a body of its own.
--
--  Linux: the X11 drag protocol (XDND), on a connection of its own; under a
--  Wayland desktop it works for a window shown through XWayland, which then
--  hands the drag to Wayland programs too. Windows: OLE's drag loop with
--  the shell's data object for the files, as Explorer drags them. macOS:
--  AppKit's drag session with a file URL for each, as Finder drags them.
--  Elsewhere no drag starts.
package Hostkit.Drag_Out is

   --  How a drag ended.
   --  Not_Started: none could start; the window goes on with its own drag.
   --  Cancelled: dropped where nothing took the files, or Escape.
   --  Copied: another program took a copy (or a link).
   --  Moved: another program moved the files.
   type Outcome is (Not_Started, Cancelled, Copied, Moved);

   --  Whether a drag can start from this program's windows: on Linux, a
   --  window shown through X11 with libX11 at hand; on Windows, always; on
   --  macOS, with AppKit loaded.
   --
   --  @return True when Start can work.
   function Available return Boolean;

   --  Carry Paths out of Window, under the pointer, until the button is
   --  released or Escape is pressed: the window waits meanwhile. Call it
   --  while the button that began the drag is still down.
   --
   --  @param Glfw_Window The GLFW window the drag leaves (its GLFWwindow).
   --  @param Paths The files and folders, absolute paths.
   --  @param Allow_Move Whether the other program may move them: asked for with
   --  Shift on Linux and Windows, by the receiver's own rules on macOS.
   --  @return How it ended.
   function Start (Glfw_Window : System.Address; Paths : String_Vectors.Vector; Allow_Move : Boolean) return Outcome;

end Hostkit.Drag_Out;
