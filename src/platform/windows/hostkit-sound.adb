with Interfaces.C;
with System;
with Hostkit.Windows_Paths;

--  winmm's PlaySoundW. With SND_ASYNC it plays on a thread of its own and returns at once,
--  and a later call, or one with no sound, ends the sound playing before.
package body Hostkit.Sound is

   subtype C_DWord is Interfaces.C.unsigned_long;
   subtype C_Bool is Interfaces.C.int;

   use type Interfaces.C.int;
   use type Interfaces.C.unsigned_long;

   function Play_Sound (Sound : System.Address; Module : System.Address; Flags : C_DWord) return C_Bool
     with Import, Convention => Stdcall, External_Name => "PlaySoundW";

   --  SND_ASYNC: return at once; SND_NODEFAULT: stay silent when the file cannot be played;
   --  SND_FILENAME: Sound names a file.
   Snd_Async      : constant C_DWord := 16#0000_0001#;
   Snd_No_Default : constant C_DWord := 16#0000_0002#;
   Snd_Filename   : constant C_DWord := 16#0002_0000#;

   function Play (Path : String) return Boolean is
   begin
      if Path'Length = 0 then
         return False;
      end if;
      declare
         Name : aliased constant Wide_String := Hostkit.Windows_Paths.Native (Path);
      begin
         return Play_Sound (Name'Address, System.Null_Address, Snd_Filename or Snd_Async or Snd_No_Default) /= 0;
      end;
   end Play;

   procedure Stop is
      --  Nothing is left to do when stopping fails: the sound just runs out.
      Stopped : C_Bool;
      pragma Unreferenced (Stopped);
   begin
      Stopped := Play_Sound (System.Null_Address, System.Null_Address, 0);
   end Stop;

end Hostkit.Sound;
