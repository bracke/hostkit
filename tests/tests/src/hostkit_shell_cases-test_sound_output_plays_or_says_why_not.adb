separate (Hostkit_Shell_Cases)
procedure Test_Sound_Output_Plays_Or_Says_Why_Not (T : in out AUnit.Test_Cases.Test_Case'Class) is
   pragma Unreferenced (T);
   use type Hostkit.Audio_Output.Outcome;
   use type Hostkit.Audio_Output.Frame_Count;
   package Out_Put renames Hostkit.Audio_Output;
   Item   : Out_Put.Device;
   Result : Out_Put.Outcome;
   Reason : Ada.Strings.Unbounded.Unbounded_String;
   --  A twentieth of a second of silence, two channels at 48 kHz: nothing is heard.
   Quiet  : constant Ada.Streams.Stream_Element_Array (1 .. 2_400 * 4) := [others => 0];
   Before : Out_Put.Frame_Count := 0;
begin
   declare
      Route : constant String := Out_Put.Default_Device;
   begin
      Assert (Route'Length <= 255 and then (for all Ch of Route => Ch /= ASCII.NUL), "invalid default device ID");
   end;
   --  A device never opened plays nothing and is not open.
   Out_Put.Write (Item, Quiet, Result, Reason);
   Assert (Result = Out_Put.Failed and then not Out_Put.Is_Open (Item) and then Out_Put.Played (Item) = 0,
           "a closed device took samples");
   Out_Put.Open (Item, 48_000, 2, "hostkit tests", Result, Reason, "bad" & ASCII.NUL & "name");
   Assert (Result in Out_Put.Refused | Out_Put.Unsupported and then not Out_Put.Is_Open (Item),
           "invalid sink must not select the default");
   Out_Put.Open (Item, 48_000, 2, "hostkit tests", Result, Reason);
   if Result /= Out_Put.Done then
      --  A CI runner has no sound server: a refusal that says why is the answer.
      Assert (Result in Out_Put.Unsupported | Out_Put.Refused and then Ada.Strings.Unbounded.Length (Reason) > 0
              and then not Out_Put.Is_Open (Item), "a refusal without a reason");
      return;
   end if;
   Out_Put.Write (Item, Quiet (1 .. 3), Result, Reason);
   Assert (Result = Out_Put.Failed, "part of a frame was taken");
   for Chunk in 1 .. 6 loop
      Out_Put.Write (Item, Quiet, Result, Reason);
      Assert (Result = Out_Put.Done, "silence refused: " & Ada.Strings.Unbounded.To_String (Reason));
      Assert (Out_Put.Played (Item) <= Out_Put.Written (Item) and then Out_Put.Played (Item) >= Before,
              "heard more than written, or less than before");
      Before := Out_Put.Played (Item);
   end loop;
   Assert (Out_Put.Written (Item) = 6 * 2_400, "frames written miscounted");
   --  Hearing moves on while the sound plays, and a drain counts it all heard.
   delay 0.2;
   Assert (Out_Put.Played (Item) > Before, "nothing more was heard while playing");
   Out_Put.Drain (Item, Result);
   Assert (Result = Out_Put.Done and then Out_Put.Played (Item) = Out_Put.Written (Item),
           "what was written was not all heard after a drain");
   --  A flush keeps the position, and writing carries on from it.
   Out_Put.Write (Item, Quiet, Result, Reason);
   Out_Put.Flush (Item);
   --  A twentieth of a second written just before cannot all have been heard: the flush dropped some.
   Assert (Out_Put.Written (Item) = Out_Put.Played (Item) and then Out_Put.Played (Item) >= 6 * 2_400
           and then Out_Put.Written (Item) < 7 * 2_400, "a flush lost the position or dropped nothing");
   Out_Put.Write (Item, Quiet, Result, Reason);
   Assert (Result = Out_Put.Done, "no writing after a flush");
   Out_Put.Close (Item);
   Out_Put.Close (Item);
   Assert (not Out_Put.Is_Open (Item) and then Out_Put.Played (Item) = 0, "closing did not close");
end Test_Sound_Output_Plays_Or_Says_Why_Not;
