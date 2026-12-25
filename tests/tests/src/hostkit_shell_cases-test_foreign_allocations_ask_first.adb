separate (Hostkit_Shell_Cases)
procedure Test_Foreign_Allocations_Ask_First
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);

   Options : Hostkit.Spawn.Options;
   Child   : Hostkit.Spawn.Process_Handle;
   Result  : Hostkit.Spawn.Status;
   Args    : Hostkit.String_Vectors.Vector;
   Settled : Boolean := False;
begin
   --  Run in a companion: the zones it wraps stay wrapped.
   Assert (Hostkit.Spawn.Start (Companion ("foreign"), Args, Options, Child) = Hostkit.Spawn.Spawn_Ok,
           "the foreign allocations companion would not start");
   for Attempt in 1 .. 600 loop
      if Hostkit.Spawn.Wait (Child, Hostkit.Spawn.Wait_Poll, Result)
        and then Result.State /= Hostkit.Spawn.Wait_Running
      then
         Settled := True;
         exit;
      end if;
      delay 0.05;
   end loop;
   Hostkit.Spawn.Release (Child);

   Assert (Settled, "the foreign allocations companion was still running thirty seconds after it started");
   Assert (Result.State = Hostkit.Spawn.Wait_Exited and then Result.Exit_Code = 0,
           "the foreign allocations companion exited" & Integer'Image (Result.Exit_Code)
           & " (see foreign.adb for what each code means)");
end Test_Foreign_Allocations_Ask_First;
