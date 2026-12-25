separate (Hostkit_Shell_Cases)
procedure Test_A_Memory_Ceiling_Refuses_What_Is_Past_It
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);

   use type Hostkit.Host.Kind;
   use type Hostkit.Memory_Ceiling.Amount;

   Options : Hostkit.Spawn.Options;
   Child   : Hostkit.Spawn.Process_Handle;
   Result  : Hostkit.Spawn.Status;
   Args    : Hostkit.String_Vectors.Vector;
   Settled : Boolean := False;
   Now     : Hostkit.Memory_Ceiling.Amount;

   Enforced : constant Boolean :=
     Hostkit.Host.Current = Hostkit.Host.Linux or else Hostkit.Host.Current = Hostkit.Host.Windows;
begin
   --  This process's own ceiling is only read, never lowered.
   Assert (Hostkit.Memory_Ceiling.Ceiling (Now) = Enforced,
           "the ceiling can be read where the host enforces one, and only there");
   Assert (Enforced or else Now = Hostkit.Memory_Ceiling.Unbounded,
           "a host with no ceiling reads none");

   Assert (Hostkit.Spawn.Start (Companion ("ceiling"), Args, Options, Child) = Hostkit.Spawn.Spawn_Ok,
           "the ceiling companion would not start");

   for Attempt in 1 .. 400 loop
      if Hostkit.Spawn.Wait (Child, Hostkit.Spawn.Wait_Poll, Result)
        and then Result.State /= Hostkit.Spawn.Wait_Running
      then
         Settled := True;
         exit;
      end if;
      delay 0.05;
   end loop;
   Hostkit.Spawn.Release (Child);

   Assert (Settled, "the ceiling companion was still running twenty seconds after it started");
   --  Where the host has no ceiling, either answer from the companion says
   --  so: a lowered data-size limit that lets the block through (10), or one
   --  the host will not take (12).
   Assert (Result.State = Hostkit.Spawn.Wait_Exited
             and then (if Enforced then Result.Exit_Code = 0 else Result.Exit_Code in 10 | 12),
           "the ceiling companion exited" & Integer'Image (Result.Exit_Code) & ", not"
           & (if Enforced then " 0" else " 10 or 12") & " (see ceiling.adb for what each code means)");
end Test_A_Memory_Ceiling_Refuses_What_Is_Past_It;
