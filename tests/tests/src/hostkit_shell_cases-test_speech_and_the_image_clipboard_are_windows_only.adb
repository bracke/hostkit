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
      when others =>
         Assert (not Hostkit.Speech.Speak ("text"), "a host without a bound speech service claimed to speak");
         Hostkit.Speech.Stop;
         Assert (not Hostkit.Image_Clipboard.Put (2, 1, Pixels, No_Png),
                 "a host without a bound clipboard claimed to hold a picture");
   end case;
end Test_Speech_And_The_Image_Clipboard_Are_Windows_Only;
