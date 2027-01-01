with Ada.Calendar;
with Hostkit.Environment;
separate (Hostkit_Shell_Cases)
procedure Test_Speech_And_The_Image_Clipboard
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   --  Two by one: a red pixel, then a half transparent blue one.
   Pixels : constant Ada.Streams.Stream_Element_Array (1 .. 8) := [255, 0, 0, 255, 0, 0, 255, 128];
   No_Png : constant Ada.Streams.Stream_Element_Array (1 .. 0) := [others => 0];
   LF : constant String := [ASCII.LF];
   --  As say -v ? prints it, names with spaces and brackets among them.
   Listing : constant String :=
     "Albert              en_US    # Hello! My name is Albert." & LF
     & "Anna                de_DE    # Hallo! Ich heisse Anna." & LF
     & "Eddy (German (Germany)) de_DE    # Hallo! Ich heisse Eddy." & LF
     & "Grandma (Deutsch (Oesterreich)) de_AT # Servus!" & LF
     & "Daniel              en_GB    # Hello! My name is Daniel." & LF
     & "a broken line" & LF;
   use Hostkit.Speech.Voices;
begin
   --  A voice for a language, chosen as text on every host.
   Assert (Mac_Voice (Listing, "de") = "Anna", "de: the first German voice, not " & Mac_Voice (Listing, "de"));
   Assert (Mac_Voice (Listing, "de-AT") = "Grandma (Deutsch (Oesterreich))", "de-AT: the Austrian voice");
   Assert (Mac_Voice (Listing, "EN-gb") = "Daniel" and then Mac_Voice (Listing, "en-CA") = "Albert",
           "a region matched, else the language's first voice");
   Assert (Mac_Voice (Listing, "fr") = "" and then Mac_Voice (Listing, "") = ""
           and then Mac_Voice ("", "de") = "" and then Mac_Voice ("Anna de_DE", "de") = "",
           "no voice: none of the language, no language, no listing, no #");
   Assert (Sapi_Markup ("a < b & c > d", 16#407#) = "<voice required=""Language=407"">a &lt; b &amp; c &gt; d</voice>",
           "markup: " & Sapi_Markup ("a < b & c > d", 16#407#));
   Assert (Sapi_Markup ("<voice>x</voice>", 0) = "&lt;voice&gt;x&lt;/voice&gt;" and then Sapi_Markup ("", 9) =
             "<voice required=""Language=9""></voice>", "markup with no language, and an empty text");
   --  A speed asked of each host in its own measure.
   Assert (Sapi_Markup ("x", 0, 100) = "x" and then Sapi_Markup ("x", 0, 200) = "<rate absspeed=""6"">x</rate>"
           and then Sapi_Markup ("x", 16#407#, 50) = "<rate absspeed=""-6""><voice required=""Language=407"">x</voice>"
             & "</rate>" and then Sapi_Markup ("x", 0, 110) = "<rate absspeed=""1"">x</rate>",
           "SAPI's rate: " & Sapi_Markup ("x", 0, 200) & " " & Sapi_Markup ("x", 0, 50));
   Assert (Dispatcher_Rate (100) = 0 and then Dispatcher_Rate (200) = 100 and then Dispatcher_Rate (50) = -100
           and then Dispatcher_Rate (150) = 50, "spd-say's rate");
   Assert (Say_Rate (100) = 175 and then Say_Rate (200) = 350 and then Say_Rate (50) = 87, "say's words a minute");
   --  Empty text is never handed to a voice, on any host.
   Assert (not Hostkit.Speech.Speak (""), "empty text was accepted for speaking");
   Assert (not Hostkit.Image_Clipboard.Put (2, 1, Pixels (1 .. 4), No_Png),
           "a picture with too few pixels was put on the clipboard");
   case Hostkit.Host.Current is
      when Hostkit.Host.Windows =>
         --  Purging nothing calls ISpVoice::Speak through its vtable slot: a wrong slot fails here.
         Hostkit.Speech.Stop;
         Assert (Hostkit.Image_Clipboard.Put (2, 1, Pixels, No_Png), "Windows refused a bitmap on its clipboard");
         Assert (not Hostkit.Speech.Failed, "SpVoice never reports a failure");
      when Hostkit.Host.Linux | Hostkit.Host.MacOS =>
         --  The speech program stood in for, so nothing is heard: sleep with the text as its
         --  argument speaks for that many seconds, false fails, true is done at once.
         Assert (not Hostkit.Speech.Speak ([1 .. Hostkit.Speech.Max_Text + 1 => 'a']), "an overlong text");
         Assert (not Hostkit.Speech.Speak ("a" & ASCII.NUL & "b"), "a text with a NUL");
         Hostkit.Speech.Use_Program ("sleep");
         Assert (Hostkit.Speech.Speak ("30", "de") and then Hostkit.Speech.Speaking, "speaking");
         Hostkit.Speech.Stop;
         Assert (not Hostkit.Speech.Speaking and then not Hostkit.Speech.Failed, "stopped");
         Assert (Hostkit.Speech.Speak ("30") and then Hostkit.Speech.Speak ("0.1", Rate => 150), "a text replaced");
         for Tick in 1 .. 200 loop
            exit when not Hostkit.Speech.Speaking;
            delay 0.05;
         end loop;
         Assert (not Hostkit.Speech.Speaking and then not Hostkit.Speech.Failed, "spoken to its end");
         Hostkit.Speech.Use_Program ("false");
         Assert (Hostkit.Speech.Speak ("x"), "a speech program started");
         for Tick in 1 .. 200 loop
            exit when not Hostkit.Speech.Speaking;
            delay 0.05;
         end loop;
         Assert (Hostkit.Speech.Failed, "and failed");
         Hostkit.Speech.Use_Program ("no-such-speech-program-anywhere");
         Assert (not Hostkit.Speech.Speak ("x") and then not Hostkit.Speech.Speaking, "no speech program");
         Hostkit.Speech.Use_Program ("");
         Assert (not Hostkit.Image_Clipboard.Put (2, 1, Pixels, No_Png), "no PNG, no picture on the clipboard");
         if Hostkit.Host.Current = Hostkit.Host.Linux then
            --  The copier stood in for, so the clipboard is left alone: dd reads the PNG to its
            --  end, false and a missing program fail, true stops reading (the write's broken
            --  pipe must not end the tests), and sleep never reads, which writing gives up on.
            declare
               use type Ada.Calendar.Time;
               Png : constant Ada.Streams.Stream_Element_Array (1 .. 4 * 1024 * 1024) := [others => 7];
               Started : Ada.Calendar.Time;
               Wayland : constant String := Hostkit.Environment.Value ("WAYLAND_DISPLAY", "");
               Display : constant String := Hostkit.Environment.Value ("DISPLAY", "");
            begin
               Hostkit.Image_Clipboard.Use_Program ("dd", "of=/dev/null status=none");
               Assert (Hostkit.Image_Clipboard.Put (2, 1, Pixels, Png), "the PNG read by the copier");
               Hostkit.Image_Clipboard.Use_Program ("false");
               Assert (not Hostkit.Image_Clipboard.Put (2, 1, Pixels, Png (1 .. 100)), "a copier that fails");
               Hostkit.Image_Clipboard.Use_Program ("no-such-copier-anywhere");
               Assert (not Hostkit.Image_Clipboard.Put (2, 1, Pixels, Png (1 .. 100)), "no copier");
               Hostkit.Image_Clipboard.Use_Program ("true");
               Assert (not Hostkit.Image_Clipboard.Put (2, 1, Pixels, Png), "a copier that stops reading");
               Hostkit.Image_Clipboard.Use_Program ("sleep", "30");
               Started := Ada.Calendar.Clock;
               Assert (not Hostkit.Image_Clipboard.Put (2, 1, Pixels, Png)
                       and then Ada.Calendar.Clock - Started < 10.0, "a copier that never reads, given up on");
               --  No display at all: no copier is started.
               Hostkit.Image_Clipboard.Use_Program ("");
               Hostkit.Environment.Clear ("WAYLAND_DISPLAY");
               Hostkit.Environment.Clear ("DISPLAY");
               Assert (not Hostkit.Image_Clipboard.Put (2, 1, Pixels, Png (1 .. 100)), "no display");
               if Wayland /= "" then
                  Hostkit.Environment.Set ("WAYLAND_DISPLAY", Wayland);
               end if;
               if Display /= "" then
                  Hostkit.Environment.Set ("DISPLAY", Display);
               end if;
            end;
         end if;
      when Hostkit.Host.Unsupported =>
         Assert (not Hostkit.Speech.Speak ("text"), "a host without a speech service claimed to speak");
         Hostkit.Speech.Stop;
         Assert (not Hostkit.Image_Clipboard.Put (2, 1, Pixels, No_Png),
                 "a host without a bound clipboard claimed to hold a picture");
   end case;
end Test_Speech_And_The_Image_Clipboard;
