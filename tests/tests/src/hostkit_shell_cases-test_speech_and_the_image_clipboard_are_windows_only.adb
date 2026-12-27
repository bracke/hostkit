separate (Hostkit_Shell_Cases)
procedure Test_Speech_And_The_Image_Clipboard_Are_Windows_Only
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   --  Two by one: a red pixel, then a half transparent blue one.
   Pixels : constant Ada.Streams.Stream_Element_Array (1 .. 8) := [255, 0, 0, 255, 0, 0, 255, 128];
   No_Png : constant Ada.Streams.Stream_Element_Array (1 .. 0) := [others => 0];
begin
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
         Assert (Hostkit.Speech.Speak ("30") and then Hostkit.Speech.Speak ("0.1"), "a text replaced");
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
         Assert (not Hostkit.Image_Clipboard.Put (2, 1, Pixels, No_Png),
                 "a host without a bound clipboard claimed to hold a picture");
      when Hostkit.Host.Unsupported =>
         Assert (not Hostkit.Speech.Speak ("text"), "a host without a speech service claimed to speak");
         Hostkit.Speech.Stop;
         Assert (not Hostkit.Image_Clipboard.Put (2, 1, Pixels, No_Png),
                 "a host without a bound clipboard claimed to hold a picture");
   end case;
end Test_Speech_And_The_Image_Clipboard_Are_Windows_Only;
