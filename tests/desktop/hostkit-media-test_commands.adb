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
   Commands.Inbox.Post ((Action => Pause, others => <>));
   Commands.Inbox.Post ((Action => Set_Rate, Level => 1.75, others => <>));
   Commands.Inbox.Post ((Action => Set_Rate, Level => 3.0, others => <>));
   Commands.Inbox.Post ((Action => Play, others => <>));
   Commands.Inbox.Take (State, Item);
   pragma Assert (Item.Action = Pause);
   Commands.Inbox.Take (State, Item);
   pragma Assert (Item.Action = Set_Rate and Item.Level = 1.75);
   Commands.Inbox.Take (State, Item);
   pragma Assert (Item.Action = Play);
   --  Two callbacks may interleave, but each producer's order must survive wraparound.
   declare
      task type Producer (Base : Natural);
      task body Producer is
      begin
         for I in 1 .. Commands.Capacity / 2 loop
            Commands.Inbox.Post ((Action => Set_Position, Microseconds => Long_Long_Integer (Base + I), others => <>));
         end loop;
      end Producer;
      A : Producer (0);
      B : Producer (100);
   begin
      null;
   end;
   begin
      Commands.Inbox.Post ((Action => Next, others => <>));
      raise Program_Error with "accepted overflow";
   exception
      when Commands.Queue_Full => null;
   end;
   declare
      Last : array (0 .. 1) of Natural := [0, 100];
      Source : Natural;
   begin
      for I in 1 .. Commands.Capacity loop
         Commands.Inbox.Take (State, Item);
         pragma Assert (Item.Action = Set_Position);
         Source := Natural (Item.Microseconds) / 100;
         Last (Source) := Last (Source) + 1;
         pragma Assert (Natural (Item.Microseconds) = Last (Source));
      end loop;
   end;
   Commands.Inbox.Post ((Action => Quit, others => <>));
   Commands.Inbox.Clear;
   Commands.Inbox.Take (State, Item);
   pragma Assert (Item.Action = None);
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
