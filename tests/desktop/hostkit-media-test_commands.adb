with Hostkit.Media.Commands;

--  Run the native callback handoff even on CI hosts without a desktop session.
procedure Hostkit.Media.Test_Commands is
   State : Snapshot := (Minimum_Rate => 0.5, Maximum_Rate => 2.0, others => <>);
   Item : Event;

   procedure Check_Rate (Value : Long_Float; Expected : Request) is
   begin
      Commands.Inbox.Post ((Action => Set_Rate, Level => Value, others => <>));
      Commands.Inbox.Take (State, Item);
      pragma Assert (Item.Action = Expected);
      pragma Assert (Item.Level = (if Expected = Set_Rate then Value else 0.0));
      Commands.Inbox.Take (State, Item);
      pragma Assert (Item.Action = None);
   end Check_Rate;
begin
   Check_Rate (0.5, Set_Rate);
   Check_Rate (1.75, Set_Rate);
   Check_Rate (2.0, Set_Rate);
   Check_Rate (0.0, None);
   Check_Rate (0.49, None);
   Check_Rate (2.01, None);
   Commands.Inbox.Post ((Action => Set_Rate, Level => 1.5, others => <>));
   State.Maximum_Rate := 1.0;
   Commands.Inbox.Take (State, Item);
   pragma Assert (Item.Action = None);
   State.Minimum_Rate := 1.0;
   Check_Rate (1.0, None);
   Commands.Inbox.Post ((Action => Set_Position, Microseconds => 123, others => <>));
   Commands.Inbox.Take (State, Item);
   pragma Assert (Item.Action = Set_Position and Item.Microseconds = 123 and Item.Level = 0.0);
end Hostkit.Media.Test_Commands;
