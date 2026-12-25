with Ada.Command_Line;
with Ada.Text_IO;
with Ada.Strings.Unbounded;

with Interfaces.C;
with System;

with Hostkit;
with Hostkit.Foreign_Allocations;
with Hostkit.Host;
with Hostkit.Pty;
with Hostkit.Spawn;

procedure Foreign is
   --  Has every allocation C makes ask first, which is only safe to try in a
   --  process of its own: the wrapped zones stay wrapped, and a test suite
   --  run on them would fail where it has nothing to do with memory.
   --
   --  With "child" it only exits 0, as the program started below. Otherwise,
   --  on macOS: 1 when Install refused, except on arm64, where the allocator
   --  does not go through the zone tables and the run ends there with 0; 2 when malloc past the bound was
   --  given, 3 calloc past it, 4 malloc within it refused, 5 realloc growing
   --  past it given, 6 realloc within it refused; 7 when a child would not
   --  start with the zones wrapped, 8 when it did not exit 0; 9 when, with no
   --  function installed again, a large malloc was refused; 11 when a child
   --  would not start on a pseudo-terminal in its own session, 12 when that
   --  one did not exit 0. Elsewhere 20 when Install claimed a hook, 21
   --  when it refused without saying why. 0 when all held.

   use type System.Address;
   use type Interfaces.C.size_t;
   use type Hostkit.Host.Kind;
   use type Hostkit.Spawn.Spawn_Outcome;
   use type Hostkit.Spawn.Wait_State;

   subtype Size_T is Interfaces.C.size_t;

   function C_Malloc (Size : Size_T) return System.Address
     with Import, Convention => C, External_Name => "malloc";
   function C_Calloc (Count, Size : Size_T) return System.Address
     with Import, Convention => C, External_Name => "calloc";
   function C_Realloc (Block : System.Address; Size : Size_T) return System.Address
     with Import, Convention => C, External_Name => "realloc";
   procedure C_Free (Block : System.Address)
     with Import, Convention => C, External_Name => "free";

   MiB   : constant := 1_024 * 1_024;
   Bound : constant := 100 * MiB;

   function Under_Bound (Bytes : Size_T) return Boolean with Convention => C;
   function Under_Bound (Bytes : Size_T) return Boolean is (Bytes <= Bound);

   procedure Finish (Code : Natural) is
   begin
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Exit_Status (Code));
   end Finish;

   --  Start this program again as a child with Options and wait for it:
   --  Not_Started, Bad_End when it did not exit 0, else 0.
   function Run_Child (Options : Hostkit.Spawn.Options; Not_Started, Bad_End : Natural) return Natural is
      Args   : Hostkit.String_Vectors.Vector;
      Child  : Hostkit.Spawn.Process_Handle;
      Result : Hostkit.Spawn.Status;
   begin
      Args.Append (Ada.Strings.Unbounded.To_Unbounded_String ("child"));
      if Hostkit.Spawn.Start (Ada.Command_Line.Command_Name, Args, Options, Child) /= Hostkit.Spawn.Spawn_Ok then
         return Not_Started;
      end if;
      for Attempt in 1 .. 400 loop
         if Hostkit.Spawn.Wait (Child, Hostkit.Spawn.Wait_Poll, Result)
           and then Result.State /= Hostkit.Spawn.Wait_Running
         then
            Hostkit.Spawn.Release (Child);
            return (if Result.State = Hostkit.Spawn.Wait_Exited and then Result.Exit_Code = 0 then 0 else Bad_End);
         end if;
         delay 0.05;
      end loop;
      Hostkit.Spawn.Release (Child);
      return Bad_End;
   end Run_Child;

   --  Say which stage is next, so a log shows where one stopped.
   procedure Stage (Name : String) is
   begin
      Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "foreign: " & Name);
      Ada.Text_IO.Flush (Ada.Text_IO.Standard_Error);
   end Stage;

   function Check return Natural is
      Hooked : constant Boolean := Hostkit.Host.Current = Hostkit.Host.MacOS;
      Block, Grown : System.Address;
      Plain : Hostkit.Spawn.Options;
      Code  : Natural;
   begin
      Stage ("install");
      if Hostkit.Foreign_Allocations.Install (Under_Bound'Unrestricted_Access) /= Hooked then
         if not Hooked then
            return (if Hostkit.Foreign_Allocations.Refusal = "" then 21 else 20);
         end if;
         Stage ("Install refused: " & Hostkit.Foreign_Allocations.Refusal);
         if Hostkit.Host.Machine_Name = "arm64" then
            --  Apple silicon's allocator does not go through the zone
            --  tables, and Install says so: nothing more to check there.
            Stage ("not reached on arm64, as Install said");
            return 0;
         end if;
         return 1;
      elsif not Hooked then
         --  Refused, as it must be here, and saying why.
         return (if Hostkit.Foreign_Allocations.Refusal = "" then 21 else 0);
      end if;

      Stage ("refusals");
      if C_Malloc (200 * MiB) /= System.Null_Address then
         return 2;
      elsif C_Calloc (200, MiB) /= System.Null_Address then
         return 3;
      end if;
      Block := C_Malloc (MiB);
      if Block = System.Null_Address then
         return 4;
      end if;
      if C_Realloc (Block, 200 * MiB) /= System.Null_Address then
         return 5;
      end if;
      Grown := C_Realloc (Block, 2 * MiB);
      if Grown = System.Null_Address then
         return 6;
      end if;
      C_Free (Grown);

      Stage ("plain child");
      Code := Run_Child (Plain, 7, 8);
      if Code /= 0 then
         return Code;
      end if;

      if Hostkit.Pty.Is_Supported and then Hostkit.Spawn.Supports_Sessions then
         declare
            Terminal : Hostkit.Pty.Pair;
            Attached : Hostkit.Spawn.Options;
         begin
            if not Hostkit.Pty.Open (Terminal) or else not Hostkit.Pty.Attach (Terminal, Attached) then
               return 11;
            end if;
            Stage ("child on a terminal");
            Code := Run_Child (Attached, 11, 12);
            Hostkit.Pty.Close_Device (Terminal);
            if Code /= 0 then
               return Code;
            end if;
         end;
      end if;

      Stage ("no function");
      if not Hostkit.Foreign_Allocations.Install (null) then
         return 1;
      end if;
      Block := C_Malloc (200 * MiB);
      if Block = System.Null_Address then
         return 9;
      end if;
      C_Free (Block);
      return 0;
   end Check;
begin
   if Ada.Command_Line.Argument_Count = 1 and then Ada.Command_Line.Argument (1) = "child" then
      Finish (0);
   else
      Finish (Check);
   end if;
end Foreign;
