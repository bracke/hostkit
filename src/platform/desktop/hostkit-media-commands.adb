package body Hostkit.Media.Commands is
   protected body Inbox is
      procedure Clear is
      begin
         Count := 0;
         Head := 0;
      end Clear;

      procedure Post (Item : Event) is
      begin
         if Item.Action = None then
            return;
         elsif Count = Capacity then
            --  Never block a native callback or overwrite accepted commands.
            raise Queue_Full;
         end if;
         Pending ((Head + Count) mod Capacity) := Item;
         Count := Count + 1;
      end Post;

      procedure Take (State : Snapshot; Item : out Event) is
      begin
         Item := (others => <>);
         --  A client may submit an arbitrary value or the range may have
         --  changed since the host displayed its transport controls.
         while Count > 0 loop
            Item := Pending (Head);
            Head := (Head + 1) mod Capacity;
            Count := Count - 1;
            exit when Item.Action /= Set_Rate or else
              (Item.Level'Valid and then Item.Level > 0.0 and then State.Minimum_Rate < State.Maximum_Rate
               and then Item.Level in State.Minimum_Rate .. State.Maximum_Rate);
            Item := (others => <>);
         end loop;
      end Take;
   end Inbox;
end Hostkit.Media.Commands;
