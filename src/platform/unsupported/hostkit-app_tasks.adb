--  A desktop entry's actions are the icon's tasks here: the program ships
--  them, and nothing is set while it runs.
package body Hostkit.App_Tasks is

   procedure Set
     (Tasks        : Task_Vectors.Vector;
      Recent_Title : String := "";
      Recent       : Task_Vectors.Vector := Task_Vectors.Empty_Vector;
      Desktop_Id   : String := "")
   is
      pragma Unreferenced (Tasks, Recent_Title, Recent, Desktop_Id);
   begin
      null;
   end Set;

   procedure Take_Chosen (Found : out Boolean; Chosen : out App_Task) is
   begin
      Found := False;
      Chosen := (others => <>);
   end Take_Chosen;

end Hostkit.App_Tasks;
