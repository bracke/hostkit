separate (Hostkit_Shell_Cases)
procedure Test_Sound_Is_Windows_Only (T : in out AUnit.Test_Cases.Test_Case'Class) is
   pragma Unreferenced (T);
begin
   --  An empty path is never handed to a sound service, on any host.
   Assert (not Hostkit.Sound.Play (""), "an empty path was accepted for playing");
   case Hostkit.Host.Current is
      when Hostkit.Host.Windows =>
         --  Stopping nothing calls PlaySoundW with no sound: a wrong binding fails to link or here.
         Hostkit.Sound.Stop;
      when others =>
         Assert (not Hostkit.Sound.Play ("/tmp/missing.wav"), "a host without a bound sound service claimed to play");
         Hostkit.Sound.Stop;
   end case;
end Test_Sound_Is_Windows_Only;
