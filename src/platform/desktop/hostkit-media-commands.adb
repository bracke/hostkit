package body Hostkit.Media.Commands is
   protected body Inbox is
      procedure Post (Item : Event) is
      begin
         Pending := Item;
      end Post;

      procedure Take (State : Snapshot; Item : out Event) is
      begin
         Item := Pending;
         Pending := (others => <>);
         --  A client may submit an arbitrary value or the range may have
         --  changed since the host displayed its transport controls.
         if Item.Action = Set_Rate and then
           (not Item.Level'Valid or else Item.Level <= 0.0 or else
            State.Minimum_Rate >= State.Maximum_Rate or else
            Item.Level not in State.Minimum_Rate .. State.Maximum_Rate)
         then
            Item := (others => <>);
         end if;
      end Take;
   end Inbox;
end Hostkit.Media.Commands;
