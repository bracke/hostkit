--  WinRT and MediaPlayer can invoke delegates outside the polling thread.
--  Keep each request and its payload together until the next window poll.
private package Hostkit.Media.Commands is
   protected Inbox is
      procedure Post (Item : Event);
      procedure Take (State : Snapshot; Item : out Event);
   private
      Pending : Event;
   end Inbox;
end Hostkit.Media.Commands;
