--  A desktop entry's actions are the icon's tasks here: the program ships
--  them, and nothing is set while it runs.
package body Hostkit.App_Tasks is

   procedure Set (Tasks : Task_Vectors.Vector) is
      pragma Unreferenced (Tasks);
   begin
      null;
   end Set;

   function Take_Chosen return Natural is (0);

end Hostkit.App_Tasks;
