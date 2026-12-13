separate (Hostkit_Suite)
procedure Test_Spawn_Observation_Preserves_Wait (T : in out AUnit.Test_Cases.Test_Case'Class) is
   pragma Unreferenced (T);
   use type Hostkit.Spawn.Spawn_Outcome;
   use type Hostkit.Spawn.Wait_State;
   Child : Hostkit.Spawn.Process_Handle;
   State : Hostkit.Spawn.Status;
   Exited : Boolean := False;
   use type Ada.Calendar.Time;
   Deadline : constant Ada.Calendar.Time := Ada.Calendar.Clock + 5.0;
begin
   Assert
     (Hostkit.Spawn.Start (Companion ("failing"), [], (others => <>), Child) = Hostkit.Spawn.Spawn_Ok,
      "the exit-observation companion did not start");
   loop
      Assert (Hostkit.Spawn.Observe_Exit (Child, Exited), "the host could not observe its child");
      exit when Exited;
      Assert (Ada.Calendar.Clock < Deadline, "the observation companion did not exit");
      delay 0.005;
   end loop;
   Assert (Hostkit.Spawn.Observe_Exit (Child, Exited) and then Exited, "repeated observation consumed exit");
   Assert
     (Hostkit.Spawn.Wait (Child, Hostkit.Spawn.Wait_Block, State)
      and then State.State = Hostkit.Spawn.Wait_Exited and then State.Exit_Code = 7,
      "observation reaped the child or lost its exit status");
   Hostkit.Spawn.Release (Child);
   Assert (not Hostkit.Spawn.Observe_Exit (Child, Exited) and then not Exited, "invalid handle was observed");
end Test_Spawn_Observation_Preserves_Wait;
