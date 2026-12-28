--  Speaking text with the host's own speech service.
--
--  Windows has one in every installation, SAPI's SpVoice, and no program that a caller could
--  start to speak a text without a shell; so on Windows the text is handed to SpVoice here,
--  escaped inside SAPI markup that asks for a voice of its language, so the text itself
--  cannot steer the voice. Linux speaks through Speech Dispatcher's spd-say and macOS
--  through say, started here as a child with the text as an argument, never through a
--  shell; their in-process services
--  (speech-dispatcher's C library, AppKit's NSSpeechSynthesizer) are not bound.
--
--  One text at a time: Speaking tells when it is done, so a caller reading a long text can
--  hand it over a sentence at a time.
package Hostkit.Speech is

   --  Most UTF-8 bytes of one text; a longer one is refused.
   Max_Text : constant := 16_000;
   --  How fast a text is spoken, in percent of the voice's own speed.
   subtype Speech_Rate is Positive range 50 .. 200;

   --  Start speaking a text, stopping any text this program was speaking.
   --
   --  Windows: SpVoice::Speak with SPF_ASYNC, SPF_PURGEBEFORESPEAK and SPF_IS_XML, on a task
   --  of this package's that owns the voice, the text escaped in Voices.Sapi_Markup asking
   --  for a voice of Language. Linux: spd-say -w, in Language where given. macOS: say, with
   --  the voice say -v ? lists for Language (Voices.Mac_Voice). Each keeps the default voice
   --  where none of Language is installed. Unsupported hosts: False. A Rate other than 100
   --  is asked of each in its own measure: spd-say -r (Voices.Dispatcher_Rate), say -r in
   --  words a minute (Voices.Say_Rate), SAPI's rate markup (Voices.Sapi_Markup). A
   --  stand-in (Use_Program) is given the text alone.
   --
   --  @param Text UTF-8 text, at most Max_Text bytes, with no NUL.
   --  @param Language An ISO language code such as "de" or "en-GB", or "" for the default;
   --         only letters, digits and '-' are taken, else it is ignored.
   --  @param Rate How fast, in percent of the voice's own speed.
   --  @return True when the host accepted the text for speaking.
   function Speak (Text : String; Language : String := ""; Rate : Speech_Rate := 100) return Boolean;

   --  Whether the text last given to Speak is still being spoken.
   function Speaking return Boolean;

   --  Whether the text last given to Speak, now done, could not be spoken: the speech
   --  program failed, as spd-say does with no Speech Dispatcher to reach. Windows: False.
   function Failed return Boolean;

   --  Stop speaking. Windows: SpVoice::Speak of nothing with SPF_PURGEBEFORESPEAK. Linux: the
   --  child ends, and spd-say -S stops what Speech Dispatcher was still saying of it. macOS:
   --  the child ends.
   procedure Stop;

   --  For tests: Linux and macOS start Program, with the text as its one argument, in place
   --  of their speech program; "" puts that back. Windows and unsupported hosts ignore it.
   procedure Use_Program (Program : String);

end Hostkit.Speech;
