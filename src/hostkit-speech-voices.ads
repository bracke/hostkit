--  Choosing a voice for a language, as text alone, so every host tests it: on
--  macOS from the list say -v ? prints, on Windows as SAPI markup asking for a
--  voice of a language around text that cannot carry markup of its own.
package Hostkit.Speech.Voices is

   --  The voice say -v ? lists for Language, or "" for none. Each line of
   --  Listing is a voice's name, its locale (such as de_DE) and then "#" and
   --  a sample; a name may hold spaces and brackets. A voice whose locale is
   --  Language with its region (de-AT finds de_AT) comes first, then one of
   --  Language's language alone, the first listed of each.
   --
   --  @param Listing What say -v ? printed.
   --  @param Language An ISO language code such as "de" or "en-GB".
   function Mac_Voice (Listing : String; Language : String) return String;

   --  Text as SAPI markup: <, > and & escaped, so nothing in it is taken as
   --  markup, and where Language_Id is not 0, inside
   --  <voice required="Language=hex">, which asks SAPI for a voice of that
   --  Windows language id (0x407 is German as spoken in Germany) and keeps
   --  the voice it has where none is installed.
   function Sapi_Markup (Text : String; Language_Id : Natural) return String;

end Hostkit.Speech.Voices;
