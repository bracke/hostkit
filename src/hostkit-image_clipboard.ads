with Ada.Streams;

--  Putting a picture on the host's clipboard, inside the program.
--
--  Windows' clipboard is the system's, reached through user32 by any thread: here a picture
--  goes onto it as a device-independent bitmap (CF_DIB), which every Windows program that
--  pastes pictures reads, and beside it as the registered "PNG" format, which keeps its
--  transparency for the programs that read that. Linux and macOS keep their clipboards in
--  the display server (Wayland, X11) and in AppKit, which are not bound here; a caller hands
--  the picture to wl-copy, xclip or osascript there, so this refuses, deliberately.
package Hostkit.Image_Clipboard is

   --  Most pixels Put takes (64 Mpx: 256 MiB as a bitmap).
   Most_Pixels : constant := 64 * 1024 * 1024;

   --  Replace the clipboard's contents with a picture.
   --
   --  Windows: OpenClipboard on a message-only window of the calling thread, made for this
   --  call and destroyed after it, EmptyClipboard, then SetClipboardData with CF_DIB and with
   --  "PNG". Opening is retried for about half a second while another program holds the
   --  clipboard. Linux, macOS and unsupported hosts: False.
   --
   --  @param Width The picture's width in pixels.
   --  @param Height Its height in pixels.
   --  @param Pixels Width * Height pixels of four bytes each (red, green, blue, alpha), top row first.
   --  @param Png The same picture encoded as PNG, or empty to put the bitmap alone.
   --  @return True when the clipboard holds the bitmap.
   function Put (Width, Height : Positive; Pixels, Png : Ada.Streams.Stream_Element_Array) return Boolean;

end Hostkit.Image_Clipboard;
