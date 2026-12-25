with Ada.Command_Line;
with Ada.Text_IO;
with Ada.Strings.Unbounded;

with GNAT.OS_Lib;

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
   --  on macOS: 1 when Install refused; 2 when malloc past the bound was
   --  given, 3 calloc past it, 4 malloc within it refused, 5 realloc growing
   --  past it given, 6 realloc within it refused; 7 when a child would not
   --  start with the zones wrapped, 8 when it did not exit 0; 9 when, with no
   --  function installed again, a large malloc was refused; 11 when a child
   --  would not start on a pseudo-terminal in its own session, 12 when that
   --  one did not exit 0; 13 when a large malloc between Begin_Unasked and
   --  End_Unasked was refused, 14 when one after End_Unasked was given; 15
   --  when a new thread's allocations did not finish. Elsewhere 20 when Install claimed a hook, 21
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

      Stage ("unasked");
      Hostkit.Foreign_Allocations.Begin_Unasked;
      Block := C_Malloc (200 * MiB);
      Hostkit.Foreign_Allocations.End_Unasked;
      if Block = System.Null_Address then
         return 13;
      end if;
      C_Free (Block);
      Block := C_Malloc (200 * MiB);
      if Block /= System.Null_Address then
         return 14;
      end if;

      --  A thread started with the zones wrapped: its first allocations,
      --  thread-local storage's among them, go through the wrappers.
      Stage ("a new thread");
      declare
         task Worker is
            entry Done (Ok : out Boolean);
         end Worker;
         task body Worker is
            Small : System.Address;
            Fine  : Boolean := True;
         begin
            for Round in 1 .. 1_000 loop
               Small := C_Malloc (64);
               Fine := Fine and then Small /= System.Null_Address;
               C_Free (Small);
            end loop;
            Hostkit.Foreign_Allocations.Begin_Unasked;
            Small := C_Malloc (200 * MiB);
            Hostkit.Foreign_Allocations.End_Unasked;
            Fine := Fine and then Small /= System.Null_Address;
            C_Free (Small);
            accept Done (Ok : out Boolean) do
               Ok := Fine;
            end Done;
         end Worker;
         Ok : Boolean := False;
      begin
         select
            Worker.Done (Ok);
         or
            delay 20.0;
            Stage ("the thread did not finish");
            --  Out at once: leaving the block would wait for the thread.
            GNAT.OS_Lib.OS_Exit (15);
         end select;
         if not Ok then
            return 15;
         end if;
      end;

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
