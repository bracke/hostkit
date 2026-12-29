--  Putting formatted text on the host's clipboard: HTML, with the same text plain beside it
--  for the programs that paste only that.
--
--  Windows' clipboard is reached through user32: the HTML goes on as the registered
--  "HTML Format" (CF_HTML, its offsets header before a whole document holding the fragment),
--  the plain text as CF_UNICODETEXT. macOS keeps its clipboard in AppKit, reached here
--  through osascript, which sets both as one record. Linux keeps its clipboard in the display
--  server, whose usual tools (wl-copy, xclip) hold one type at a time, so HTML alone would
--  leave nothing plain to paste: Put refuses there, deliberately, as on unsupported hosts.
package Hostkit.Rich_Clipboard is
   --  Most bytes of HTML and plain text together Put takes: macOS passes both, as
   --  hexadecimal, on osascript's command line, which the system caps near 1 MiB.
   Most_Bytes : constant := 200_000;
   --  Replace the clipboard's contents with Fragment, an HTML fragment in UTF-8, and Plain,
   --  the same in plain UTF-8 text.
   --
   --  Windows: as Hostkit.Image_Clipboard opens it, then SetClipboardData with
   --  CF_UNICODETEXT and "HTML Format". macOS: osascript, setting the clipboard to a record
   --  of the two as data, waited for. Linux and unsupported hosts: False.
   --
   --  @param Fragment The HTML: what goes between a document's body tags.
   --  @param Plain The text the HTML shows.
   --  @return True when the clipboard holds both.
   function Put (Fragment, Plain : String) return Boolean;
   --  The CF_HTML document holding Fragment: its header of byte offsets, then the document.
   --  Visible on every host, for tests.
   function Windows_Document (Fragment : String) return String;
end Hostkit.Rich_Clipboard;
