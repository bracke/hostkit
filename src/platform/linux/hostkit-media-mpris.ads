--  @summary
--  MPRIS on a private connection to the user's Linux session bus.
package Hostkit.Media.Mpris is
   --  Publish a snapshot, handle a bounded set of pending calls or close the connection.
   --  @param Enabled Whether to expose controls to other processes in this user session.
   --  @param State Confirmed player state in microseconds.
   --  @param Item One validated transport request or None.
   --  @param Available True while the bus name is owned.
   procedure Poll (Enabled : Boolean; State : Snapshot; Item : out Event; Available : out Boolean);
end Hostkit.Media.Mpris;
