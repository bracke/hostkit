--  This host plays sound through a program a caller starts, not a service bound here.
package body Hostkit.Sound is

   function Play (Path : String) return Boolean is
      pragma Unreferenced (Path);
   begin
      return False;
   end Play;

   procedure Stop is null;

end Hostkit.Sound;
