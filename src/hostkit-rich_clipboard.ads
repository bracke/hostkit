--  Putting formatted text on the host's clipboard: HTML, with the same text plain beside it
--  for the programs that paste only that.
--
--  Windows' clipboard is reached through user32: the HTML goes on as the registered
--  "HTML Format" (CF_HTML, its offsets header before a whole document holding the fragment),
--  the plain text as CF_UNICODETEXT. macOS keeps its clipboard in AppKit, reached here
--  through osascript, which sets both as one record. On Linux the clipboard is the X
--  display's CLIPBOARD selection, held by a window of an X connection Hostkit makes
--  (libxcb, loaded when first needed) and answered from a thread of its own: text/html,
--  and UTF8_STRING and text/plain, for as long as no other program takes it. A program on a
--  Wayland desktop that draws through XWayland (as GLFW 3.3 does) is bridged to Wayland's
--  clipboard by the compositor. With no X display Put refuses, as on unsupported hosts.
package Hostkit.Rich_Clipboard is
   --  Most bytes of HTML and plain text together Put takes: macOS passes both, as
   --  hexadecimal, on osascript's command line, which the system caps near 1 MiB.
   Most_Bytes : constant := 200_000;
   --  Replace the clipboard's contents with Fragment, an HTML fragment in UTF-8, and Plain,
   --  the same in plain UTF-8 text.
   --
   --  Windows: as Hostkit.Image_Clipboard opens it, then SetClipboardData with
   --  CF_UNICODETEXT and "HTML Format". macOS: osascript, setting the clipboard to a record
   --  of the two as data, waited for. Linux: the CLIPBOARD selection taken and served, the
   --  HTML after a UTF-8 charset declaration; False with no X display (DISPLAY unset), no
   --  libxcb, or where the selection was not given. Unsupported hosts: False.
   --
   --  @param Fragment The HTML: what goes between a document's body tags.
   --  @param Plain The text the HTML shows.
   --  @return True when the clipboard holds both.
   function Put (Fragment, Plain : String) return Boolean;

   --  For tests: Linux takes and serves the selection Name in place of CLIPBOARD, so the
   --  person's clipboard is left alone; "" puts CLIPBOARD back. Other hosts ignore it.
   procedure Use_Selection (Name : String);
   --  The CF_HTML document holding Fragment: its header of byte offsets, then the document.
   --  Visible on every host, for tests.
   function Windows_Document (Fragment : String) return String;
end Hostkit.Rich_Clipboard;
