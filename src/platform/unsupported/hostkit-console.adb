--  A host without a body of its own: no console model is known, so there is
--  nothing to give up.
package body Hostkit.Console is

   procedure Release_Unshared_Console is
   begin
      null;
   end Release_Unshared_Console;

end Hostkit.Console;
