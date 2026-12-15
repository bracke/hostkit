with Ada.Containers.Vectors;
with Interfaces;

--  The icon the host's desktop shell shows for a file, as RGBA pixels.
--
--  Why this is here: on Windows a program's icon is not a file a program can
--  find by name, as a freedesktop icon theme's is: it is inside the program,
--  named by a shortcut (.lnk), an Internet shortcut (.url) or a ClickOnce
--  reference, and only the shell resolves it. What the caller wants is the
--  same everywhere -- the picture the shell would draw for that file -- so
--  the shell is asked.
--
--  What each host does:
--
--  * Windows: the shell's IShellItemImageFactory, asked for the item's icon
--    (never a thumbnail of its contents) at the size wanted, read back from
--    the bitmap it returns through GetDIBits. COM is opened on the calling
--    thread for the call and closed again.
--  * macOS: NSWorkspace's iconForFile: -- the Finder's icon, an .app bundle's own --
--    drawn into an RGBA bitmap of the size wanted; AppKit and CoreGraphics are
--    opened by name at the first call, never linked.
--  * Linux and any other host: no icon (Supported is False). A Linux
--    desktop names its icons in .desktop files and icon themes, which the
--    caller resolves itself.
--
--  Task safety: any task may call Icon_Of; each call opens and closes its own
--  COM apartment (Windows) or autorelease pool (macOS) and objects.
package Hostkit.Shell_Icons is

   package Byte_Vectors is new Ada.Containers.Vectors (Natural, Interfaces.Unsigned_8, "=" => Interfaces."=");

   --  Whether this host's shell gives icons at all.
   --
   --  @return True on Windows and macOS.
   function Supported return Boolean;

   --  The icon the shell shows for Path, Size x Size or near it.
   --
   --  @param Path The file, as UTF-8 (a shortcut, a program, any file).
   --  @param Size The side wanted, in pixels.
   --  @param Width The icon's width; 0 when the shell gave none.
   --  @param Height The icon's height; 0 when the shell gave none.
   --  @param Rgba 4 * Width * Height bytes, R, G, B, A each, rows from the
   --    top, alpha not premultiplied; empty when the shell gave none.
   procedure Icon_Of
     (Path   : String;
      Size   : Positive;
      Width  : out Natural;
      Height : out Natural;
      Rgba   : out Byte_Vectors.Vector);

end Hostkit.Shell_Icons;
