with System;
with Ada.Strings.Unbounded;
package Hostkit.Media is
   --  User-session transport bridge. Poll from a single native window thread.
   --  Use Hostkit.Media.Native.Poll on Linux, Windows and macOS. Disable on shutdown.
   --  Linux publishes MPRIS and a status notifier. Windows exposes system media controls.
   --  macOS publishes Now Playing metadata and subscribes to remote commands.

   --  UTF-8 metadata and translated captions supplied by the application.
   subtype Text is Ada.Strings.Unbounded.Unbounded_String;
   --  @enum Stopped No active playback.
   --  @enum Playing The consumed position is advancing.
   --  @enum Paused Playback can resume from the supplied position.
   type Mode is (Stopped, Playing, Paused);
   --  Menu labels in show, browse, toggle, next and quit order.
   type Captions is array (1 .. 5) of Text;
   --  @field Window Native window handle for Windows system transport controls.
   --  @field Menu Application menu labels.
   --  @field App Human-readable application name.
   --  @field Desktop Desktop entry identifier without the extension.
   --  @field Name Service identifier suitable for the final component of a D-Bus name.
   --  @field Title Current media title.
   --  @field Artist Performer name.
   --  @field Album Collection name.
   --  @field State Last confirmed transport state.
   --  @field Generation Unique serial for this occurrence.
   --  @field Position Consumed time in microseconds.
   --  @field Length Duration in microseconds or zero when unknown.
   --  @field Volume Linear gain with unity at 1.0.
   --  @field Rate Configured playback multiplier, including when paused.
   --  @field Minimum_Rate Lowest available playback multiplier.
   --  @field Maximum_Rate Highest available playback multiplier.
   --  @field Seekable Absolute and relative positioning available.
   --  @field Can_Play The application can start playback.
   --  @field Has_Next The application can advance.
   --  @field Has_Previous The application can go back.
   type Snapshot is record
      Window : System.Address := System.Null_Address;
      Menu : Captions;
      App, Desktop, Name, Title, Artist, Album : Text;
      State : Mode := Stopped;
      Generation : Natural := 0;
      Position, Length : Long_Long_Integer := 0;
      Volume : Long_Float := 1.0;
      Rate, Minimum_Rate, Maximum_Rate : Long_Float := 1.0;
      Seekable, Can_Play, Has_Next, Has_Previous : Boolean := False;
   end record;
   --  @enum None No request available.
   --  @enum Show Reveal the player.
   --  @enum Browse Reveal the collection.
   --  @enum Quit Terminate the application.
   --  @enum Play Begin or resume playback.
   --  @enum Pause Suspend playback.
   --  @enum Toggle Switch between play and pause.
   --  @enum Stop End playback.
   --  @enum Next Advance to the next item.
   --  @enum Previous Return to the preceding item.
   --  @enum Seek Adjust the position by a signed offset.
   --  @enum Set_Position Seek to an absolute time.
   --  @enum Set_Volume Change the linear gain.
   --  @enum Set_Rate Change the playback multiplier within the advertised bounds.
   type Request is (None, Show, Browse, Quit, Play, Pause, Toggle, Stop, Next, Previous,
                    Seek, Set_Position, Set_Volume, Set_Rate);
   --  @field Action Validated request for the application's own dispatch loop.
   --  @field Microseconds Signed offset for Seek or absolute time for Set_Position.
   --  @field Level Requested linear gain for Set_Volume or multiplier for Set_Rate.
   type Event is record
      Action : Request := None;
      Microseconds : Long_Long_Integer := 0;
      Level : Long_Float := 0.0;
   end record;
   --  Publish a snapshot and consume at most one pending event.
   --  @param Enabled Publish when true and revoke the registration when false.
   --  @param State Latest application metadata and capabilities.
   --  @param Item One request, or None when idle.
   --  @param Available True while the host registration is active.
   type Pump is access procedure (Enabled : Boolean; State : Snapshot; Item : out Event; Available : out Boolean);
end Hostkit.Media;
