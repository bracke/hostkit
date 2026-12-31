--  WinRT and MediaPlayer can invoke delegates outside the polling thread.
--  Keep each request and its payload together until the next window poll.
private package Hostkit.Media.Commands is
   Capacity : constant := 64;
   type Buffer is array (0 .. Capacity - 1) of Event;
   Queue_Full : exception;
   protected Inbox is
      procedure Clear;
      procedure Post (Item : Event);
      procedure Take (State : Snapshot; Item : out Event);
   private
      Pending : Buffer;
      Head : Natural range Buffer'Range := 0;
      Count : Natural range 0 .. Capacity := 0;
   end Inbox;
end Hostkit.Media.Commands;
