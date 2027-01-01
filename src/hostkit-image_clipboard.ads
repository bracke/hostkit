with Ada.Streams;

--  Putting a picture on the host's clipboard, inside the program.
--
--  Windows' clipboard is the system's, reached through user32 by any thread: here a picture
--  goes onto it as a device-independent bitmap (CF_DIB), which every Windows program that
--  pastes pictures reads, and beside it as the registered "PNG" format, which keeps its
--  transparency for the programs that read that. macOS's is AppKit's general pasteboard,
--  where the picture goes as PNG data (public.png). Linux keeps its clipboard in the display
--  server, held by a program that answers those pasting: the PNG is handed to wl-copy under
--  Wayland, else to xclip under X11, as image/png, which read it and go on serving it in the
--  background.
package Hostkit.Image_Clipboard is

   --  Most pixels Put takes (64 Mpx: 256 MiB as a bitmap).
   Most_Pixels : constant := 64 * 1024 * 1024;

   --  Replace the clipboard's contents with a picture.
   --
   --  Windows: OpenClipboard on a message-only window of the calling thread, made for this
   --  call and destroyed after it, EmptyClipboard, then SetClipboardData with CF_DIB and with
   --  "PNG". Opening is retried for about half a second while another program holds the
   --  clipboard. macOS: clearContents, then setData:forType: with Png as public.png. Linux:
   --  Png written to wl-copy --type image/png where WAYLAND_DISPLAY is set and wl-copy is
   --  found, else to xclip -selection clipboard -t image/png -i where DISPLAY is set and xclip
   --  is found, waiting at most five seconds for it to read; SIGPIPE is ignored while it is
   --  written. macOS and Linux need Png, and take no bitmap alone. Unsupported hosts: False.
   --
   --  @param Width The picture's width in pixels.
   --  @param Height Its height in pixels.
   --  @param Pixels Width * Height pixels of four bytes each (red, green, blue, alpha), top row first.
   --  @param Png The same picture encoded as PNG, or empty to put the bitmap alone.
   --  @return True when the clipboard holds the picture: on Linux, when the copier read it
   --  all and went into the background (exit status 0), or still runs after five seconds.
   function Put (Width, Height : Positive; Pixels, Png : Ada.Streams.Stream_Element_Array) return Boolean;

   --  For tests: Linux hands the PNG to Program, with Arguments (separated by spaces), in
   --  place of wl-copy or xclip, whatever display runs; "" puts those back. Windows, macOS
   --  and unsupported hosts ignore it.
   procedure Use_Program (Program : String; Arguments : String := "");

end Hostkit.Image_Clipboard;
