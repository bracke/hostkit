--  Linux and macOS: a program has standard streams from whoever started it,
--  and no console windows; nothing to do.
package body Hostkit.Console is

   procedure Attach_To_Parent_Console is
   begin
      null;
   end Attach_To_Parent_Console;

end Hostkit.Console;
