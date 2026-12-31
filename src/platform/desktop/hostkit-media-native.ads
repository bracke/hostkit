--  @summary
--  Opt-in desktop transport and metadata publishing on Windows and macOS.
package Hostkit.Media.Native is
   --  Dispatch native transport commands on the owner window thread.
   --  Windows uses the extended system media controls for playback speed.
   --  macOS offers quarter-speed steps plus the bounds and current rate.
   --  Both discard rate requests outside the current snapshot range.
   --  Poll returns one command at a time in arrival order. Both hosts
   --  reject new commands when 64 are pending and clear them on disconnect.
   --  @param Enabled Whether to publish local media state and receive commands.
   --  @param State Confirmed player state in microseconds.
   --  @param Item One request for the application's own dispatch loop.
   --  @param Available True while registered with the system.
   procedure Poll (Enabled : Boolean; State : Snapshot; Item : out Event; Available : out Boolean);
end Hostkit.Media.Native;
