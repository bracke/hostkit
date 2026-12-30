with Ada.Streams;
with Ada.Strings.Unbounded;
with Interfaces;
with System;
--  Playing sound on the host's default output, as interleaved signed 16-bit
--  little-endian samples at the rate and channel count the caller names,
--  and telling how much of it has been heard.
--
--  Why this is here: how a program plays sound differs entirely by host.
--  Linux plays through its sound server -- PipeWire or PulseAudio, which
--  both speak PulseAudio's protocol -- macOS through Core Audio, Windows
--  through winmm or WASAPI. The caller wants the same thing from all of
--  them: samples taken in order, the server converting to whatever the
--  device plays, the position the listener has reached (so a picture can
--  follow the sound), and a refusal it can show when there is no output.
--
--  What each host does:
--
--  * Linux: PulseAudio's "simple" library (libpulse-simple.so.0), opened by
--    name at the first Open, never linked -- a host without it runs
--    everything else and refuses here with Unsupported. pipewire-pulse
--    answers the same calls. The server is asked to keep a tenth of a
--    second queued and to start at once, without waiting for that much;
--    Write waits while it holds that much. Played is what was written less
--    the server's latency, which counts what is queued and what the device
--    holds.
--  * Windows: winmm's waveOut on the wave mapper, with four buffers of a
--    twentieth of a second; Write waits for one to be free, and Played is
--    waveOutGetPosition in samples.
--  * macOS: AudioToolbox's output queue, the framework opened by name, with
--    six buffers of a fiftieth of a second; Played counts the buffers the
--    queue has handed back, so it moves a fiftieth of a second at a time.
--    Flush disposes of the queue, and the next Write makes a new one.
--
--  On Windows and macOS a Write gives up after three seconds of no buffer
--  coming free, answering Failed rather than waiting for ever.
--
--  Nothing played is written anywhere else: the samples go to the host and
--  nowhere else.
--
--  Task safety: a Device belongs to one task. Finding the library is done
--  once, under a lock.
package Hostkit.Audio_Output is

   --  The most channels a stream may have.
   Most_Channels : constant := 8;

   --  The rates a stream may have.
   subtype Sample_Rate is Positive range 8_000 .. 192_000;

   --  The channel counts a stream may have.
   subtype Channel_Count is Positive range 1 .. Most_Channels;

   --  Frames heard: a count of samples per channel.
   subtype Frame_Count is Interfaces.Unsigned_64;

   --  What an Open or a Write came to.
   type Outcome is
     (Done,
      --  This host, or this build on it, cannot play: the library is not
      --  there, or the host is one not yet done.
      Unsupported,
      --  The sound server answered no: no output, no server, no format it
      --  takes. Reason says what it said.
      Refused,
      --  A write failed part way: the device unplugged, the server gone.
      Failed);

   --  Report whether this host can play at all: the library found.
   --
   --  @return True when an Open can succeed.
   function Is_Supported return Boolean;

   --  Enumerate local playback destinations supported by named Open.
   --  @return Up to 64 server IDs. Empty if enumeration is unavailable or failed.
   function Devices return String_Vectors.Vector;

   --  Query the current default playback route without opening a stream.
   --  @return Local device ID, or empty if the host cannot identify the route.
   function Default_Device return String;

   type Device is limited private;

   --  Open the default output or an explicitly named local sink.
   --
   --  @param Item The device; closed first.
   --  @param Rate Frames a second.
   --  @param Channels Samples in a frame, interleaved.
   --  @param Name What the sound server may show for the stream, such as the
   --    program's name.
   --  @param Result Done, Unsupported or Refused.
   --  @param Reason Why not, in the server's words; empty when Done.
   --  @param Device_Id Empty for system default. Otherwise use a local ID from Devices.
   --    Other hosts refuse nonempty names with Unsupported.
   procedure Open
     (Item     : in out Device;
      Rate     : Sample_Rate;
      Channels : Channel_Count;
      Name     : String;
      Result   : out Outcome;
      Reason   : out Ada.Strings.Unbounded.Unbounded_String;
      Device_Id : String := "");

   --  Hand samples to the host, waiting while it holds as much as it keeps
   --  queued.
   --
   --  @param Item An open device.
   --  @param Data Whole frames of interleaved signed 16-bit little-endian
   --    samples.
   --  @param Result Done or Failed.
   --  @param Reason Why not; empty when Done.
   procedure Write
     (Item   : in out Device;
      Data   : Ada.Streams.Stream_Element_Array;
      Result : out Outcome;
      Reason : out Ada.Strings.Unbounded.Unbounded_String);

   --  How much of what was written has been heard, never more than was
   --  written and never less than before. Once the host has nothing left to
   --  play it may still count the device's own delay, a few hundredths of a
   --  second, as not yet heard; Drain settles that at the end of a sound.
   --
   --  @param Item A device.
   --  @return Frames heard since Open; 0 when it is not open.
   function Played (Item : Device) return Frame_Count;

   --  How much has been written and not dropped.
   --
   --  @param Item A device.
   --  @return Frames written since Open, less those a Flush dropped.
   function Written (Item : Device) return Frame_Count;

   --  Drop what is queued and not yet heard: the sound stops, Played stays
   --  where hearing stopped, and Written comes back to it, so the next
   --  Write carries on from there. This is how a player pauses.
   --
   --  @param Item A device.
   procedure Flush (Item : in out Device);

   --  Wait until what was written has all been heard, at most three seconds
   --  more than it takes to play, and count it all heard: the end of a sound.
   --
   --  @param Item A device.
   --  @param Result Done, or Failed when the host would not say.
   procedure Drain (Item : in out Device; Result : out Outcome);

   --  Close the device, dropping what is not yet heard. Idempotent.
   --
   --  @param Item The device.
   procedure Close (Item : in out Device);

   --  @param Item A device.
   --  @return Whether it is open.
   function Is_Open (Item : Device) return Boolean;

private
   --  The host's stream and its counts, on the heap, as each body keeps them.
   type Device is limited record
      Stream : System.Address := System.Null_Address;
   end record;
end Hostkit.Audio_Output;
