--  This host speaks through a program a caller starts, not a service bound here.
package body Hostkit.Speech is

   function Speak (Text : String) return Boolean is
      pragma Unreferenced (Text);
   begin
      return False;
   end Speak;

   procedure Stop is null;

end Hostkit.Speech;
