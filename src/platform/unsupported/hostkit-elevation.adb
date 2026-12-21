--  A host this crate does not know: it cannot tell how to ask for the
--  administrator's rights, so it says it cannot.
package body Hostkit.Elevation is

   function Available return Boolean is (False);

   function Launch (Program : String; Arguments : String_Vectors.Vector) return Boolean is
      pragma Unreferenced (Program, Arguments);
   begin
      return False;
   end Launch;

end Hostkit.Elevation;
