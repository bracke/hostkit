--  Linux and macOS: no console is created for a program, so there is none to
--  give up.
package body Hostkit.Console is

   procedure Release_Unshared_Console is
   begin
      null;
   end Release_Unshared_Console;

end Hostkit.Console;
