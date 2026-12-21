--  macOS gives a program with a window no administrator's rights: an
--  authorization runs a tool, not an application. So it says it cannot.
package body Hostkit.Elevation is

   function Available return Boolean is (False);

   function Launch (Program : String; Arguments : String_Vectors.Vector) return Boolean is
      pragma Unreferenced (Program, Arguments);
   begin
      return False;
   end Launch;

end Hostkit.Elevation;
