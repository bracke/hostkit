--  This host's clipboard is the display server's or AppKit's, which are not bound here.
package body Hostkit.Image_Clipboard is

   function Put (Width, Height : Positive; Pixels, Png : Ada.Streams.Stream_Element_Array) return Boolean is
      pragma Unreferenced (Width, Height, Pixels, Png);
   begin
      return False;
   end Put;

end Hostkit.Image_Clipboard;
