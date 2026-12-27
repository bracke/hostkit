--  Playing a WAV file with the host's own sound service, inside the program.
--
--  Windows has one in every installation, winmm's PlaySound, and no program that a caller
--  could start to play a file without a shell; so on Windows the file is handed to
--  PlaySound here. Linux and macOS play through programs (pw-play, paplay, aplay, afplay)
--  that a caller starts with the file as an argument, and their in-process services
--  (PipeWire's and PulseAudio's C libraries, Core Audio) are not bound here: there both
--  calls refuse, deliberately, rather than pretend to play.
package Hostkit.Sound is

   --  Start playing a WAV file, stopping any sound this program was playing.
   --
   --  Windows: PlaySoundW with SND_FILENAME, SND_ASYNC and SND_NODEFAULT, so the call returns
   --  at once and a file that cannot be played stays silent rather than ringing the default
   --  sound. The file must stay in place until the sound ends or Stop is called. Linux,
   --  macOS and unsupported hosts: False.
   --
   --  @param Path UTF-8 path of a WAV file.
   --  @return True when the host accepted the file for playing.
   function Play (Path : String) return Boolean;

   --  Stop playing. Windows: PlaySoundW of nothing; elsewhere there is nothing this package
   --  started, so nothing happens.
   procedure Stop;

end Hostkit.Sound;
