--  No shell here gives icons: the caller resolves a freedesktop icon name
--  itself (or a host gets no icon).
package body Hostkit.Shell_Icons is

   function Supported return Boolean is (False);

   procedure Icon_Of
     (Path   : String;
      Size   : Positive;
      Width  : out Natural;
      Height : out Natural;
      Rgba   : out Byte_Vectors.Vector)
   is
      pragma Unreferenced (Path, Size);
   begin
      Width := 0;
      Height := 0;
      Rgba.Clear;
   end Icon_Of;

end Hostkit.Shell_Icons;
