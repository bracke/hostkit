--  Speaking text with the host's own speech service, inside the program.
--
--  Windows has one in every installation, SAPI's SpVoice, and no program that a caller could
--  start to speak a text without a shell; so on Windows the text is handed to SpVoice here,
--  always as plain text, never as SAPI markup, so a document cannot steer the voice. Linux
--  and macOS speak through programs (spd-say, say) that a caller starts with the text as an
--  argument, and their in-process services (speech-dispatcher's C library, AppKit's
--  NSSpeechSynthesizer) are not bound here: there both calls refuse, deliberately, rather
--  than pretend to speak.
package Hostkit.Speech is

   --  Start speaking a text, stopping any text this program was speaking.
   --
   --  Windows: SpVoice::Speak with SPF_ASYNC, SPF_PURGEBEFORESPEAK and SPF_IS_NOT_XML, on a
   --  task of this package's that owns the voice. Linux, macOS and unsupported hosts: False.
   --
   --  @param Text UTF-8 text.
   --  @return True when the host accepted the text for speaking.
   function Speak (Text : String) return Boolean;

   --  Stop speaking. Windows: SpVoice::Speak of nothing with SPF_PURGEBEFORESPEAK; elsewhere
   --  there is nothing this package started, so nothing happens.
   procedure Stop;

end Hostkit.Speech;
