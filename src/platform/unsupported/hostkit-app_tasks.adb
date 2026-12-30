--  A desktop entry's actions are the icon's tasks here: the program ships
--  them, and nothing is set while it runs.
package body Hostkit.App_Tasks is

   procedure Set
     (Tasks        : Task_Vectors.Vector;
      Recent_Title : String := "";
      Recent       : Task_Vectors.Vector := Task_Vectors.Empty_Vector;
      Desktop_Id   : String := "")
   is
      Outcome : Publication;
   begin
      Publish (Outcome, Tasks, Recent_Title, Recent, "", Task_Vectors.Empty_Vector, Desktop_Id);
   end Set;

   procedure Publish
     (Result       : out Publication;
      Tasks        : Task_Vectors.Vector;
      Recent_Title : String;
      Recent       : Task_Vectors.Vector;
      Other_Title  : String;
      Other        : Task_Vectors.Vector;
      Desktop_Id   : String)
   is
      pragma Unreferenced (Tasks, Recent_Title, Recent, Other_Title, Other, Desktop_Id);
   begin
      Result := Unsupported;
   end Publish;

   procedure Take_Chosen (Found : out Boolean; Chosen : out App_Task) is
   begin
      Found := False;
      Chosen := (others => <>);
   end Take_Chosen;

end Hostkit.App_Tasks;
