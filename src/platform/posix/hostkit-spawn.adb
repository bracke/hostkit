with Ada.Strings.Unbounded;

with Interfaces.C.Strings;
with Interfaces.C;

with System;

with Hostkit.Posix;
with Hostkit.Posix_Abi;

package body Hostkit.Spawn is

   use Ada.Strings.Unbounded;
   use type Interfaces.C.int;
   use type Interfaces.C.long;
   use type Interfaces.C.Strings.chars_ptr;
   use type Hostkit.Descriptors.Descriptor;
   use type Hostkit.Signals.Signal;

   subtype C_Int is Interfaces.C.int;
   subtype C_Long is Interfaces.C.long;

   --  waitpid options. WUNTRACED and WCONTINUED are what make a stop and a
   --  resume visible at all; without them Ctrl-Z looks to the parent like
   --  nothing happened, and a shell cannot tell a suspended job from a running
   --  one. WCONTINUED differs between the hosts (Hostkit.Posix_Abi).
   WNOHANG    : constant C_Int := 1;
   WUNTRACED  : constant C_Int := 2;
   WCONTINUED : constant C_Int := Hostkit.Posix_Abi.WCONTINUED;

   --  errno values Start distinguishes, so that a shell can say which of the
   --  four things went wrong rather than "it did not run". ELOOP and
   --  ENAMETOOLONG differ between the hosts (Hostkit.Posix_Abi).
   E_Noent   : constant := 2;
   E_Acces   : constant := 13;
   E_Isdir   : constant := 21;
   E_Noexec  : constant := 8;
   E_Perm    : constant := 1;
   E_Intr    : constant := 4;
   E_Notdir  : constant := 20;
   E_Loop    : constant := Hostkit.Posix_Abi.E_Loop;
   E_Nametoolong : constant := Hostkit.Posix_Abi.E_Nametoolong;

   Exec_Failed_Status : constant C_Int := 127;

   type C_String_Array is
     array (Natural range <>) of aliased Interfaces.C.Strings.chars_ptr
     with Convention => C;

   function Fork return C_Int
     with Import => True, Convention => C, External_Name => "fork";
   function Setpgid (Pid, Pgid : C_Int) return C_Int
     with Import => True, Convention => C, External_Name => "setpgid";
   function Tcsetpgrp (Fd, Pgid : C_Int) return C_Int
     with Import => True, Convention => C, External_Name => "tcsetpgrp";
   function Chdir (Path : Interfaces.C.Strings.chars_ptr) return C_Int
     with Import => True, Convention => C, External_Name => "chdir";
   function Execvp (File : Interfaces.C.Strings.chars_ptr; Argv : System.Address) return C_Int
     with Import => True, Convention => C, External_Name => "execvp";
   procedure Underscore_Exit (Status : C_Int)
     with Import => True, Convention => C, External_Name => "_exit";
   function Waitpid (Pid : C_Int; Status : System.Address; Options : C_Int) return C_Int
     with Import => True, Convention => C, External_Name => "waitpid";
   function Kill (Pid : C_Int; Signal : C_Int) return C_Int
     with Import => True, Convention => C, External_Name => "kill";
   function C_Write (Fd : C_Int; Buffer : System.Address; Count : C_Long) return C_Long
     with Import => True, Convention => C, External_Name => "write";
   function C_Read (Fd : C_Int; Buffer : System.Address; Count : C_Long) return C_Long
     with Import => True, Convention => C, External_Name => "read";
   function C_Signal (Sig : C_Int; Handler : System.Address) return System.Address
     with Import => True, Convention => C, External_Name => "signal";
   function Errno return C_Int renames Hostkit.Posix.Errno;
   function Getpgrp return C_Int
     with Import => True, Convention => C, External_Name => "getpgrp";
   function Setsid return C_Int
     with Import => True, Convention => C, External_Name => "setsid";

   --  A signal *mask* is not a disposition, and fork and exec both keep it. A
   --  child that inherits a blocked SIGINT cannot be interrupted however its
   --  dispositions were reset -- and a caller that uses Ada tasking has a mask
   --  it never chose, because the run-time blocks signals in the threads it
   --  makes. So the mask is emptied beside the dispositions.
   --
   --  sigset_t is 128 bytes here and 4 on macOS; a buffer of the larger size
   --  is safe on both, and sigemptyset fills whichever the host uses.
   type Signal_Set is array (1 .. 128) of Interfaces.Unsigned_8
     with Convention => C;

   SIG_SETMASK : constant C_Int := Hostkit.Posix_Abi.SIG_SETMASK;

   function Sigemptyset (Set : System.Address) return C_Int
     with Import => True, Convention => C, External_Name => "sigemptyset";
   function Sigprocmask
     (How : C_Int; Set : System.Address; Old : System.Address) return C_Int
     with Import => True, Convention => C, External_Name => "sigprocmask";

   --  TIOCSCTTY: "make this terminal my controlling terminal". Linux has a
   --  small number for it and BSD encodes the direction and size into it, so it
   --  comes from Hostkit.Posix_Abi.
   TIOCSCTTY : constant Interfaces.C.unsigned_long := Hostkit.Posix_Abi.TIOCSCTTY;

   --  ioctl is variadic, ioctl (int, unsigned long, ...), and declared so: on
   --  Apple silicon a variadic argument goes on the stack rather than in a
   --  register, and a call made as if to a fixed-argument function hands the
   --  callee whatever the register held. On x86-64 and on Linux the two
   --  conventions pass this call alike.
   function Ioctl
     (Fd : C_Int; Request : Interfaces.C.unsigned_long; Argument : System.Address)
      return C_Int
     with Import => True, Convention => C_Variadic_2, External_Name => "ioctl";

   SIG_DFL : constant System.Address := System.Null_Address;

   --  SIGKILL is 9 on every host this body is built for.
   SIGKILL : constant C_Int := 9;

   --  waitpid, again for as long as a signal interrupts it. A signal that arrives
   --  while the caller blocks says nothing about the child, and answering it with
   --  "no such child" would lose a status the kernel is still holding.
   function Waitpid_Retrying (Pid : C_Int; Status : System.Address; Options : C_Int) return C_Int;

   ----------------------
   -- Waitpid_Retrying --
   ----------------------

   function Waitpid_Retrying (Pid : C_Int; Status : System.Address; Options : C_Int) return C_Int is
      Collected : C_Int;
   begin
      loop
         Collected := Waitpid (Pid, Status, Options);
         exit when Collected >= 0 or else Errno /= E_Intr;
      end loop;

      return Collected;
   end Waitpid_Retrying;

   function To_Native (Item : Hostkit.Descriptors.Descriptor) return C_Int;

   ---------------
   -- To_Native --
   ---------------

   function To_Native (Item : Hostkit.Descriptors.Descriptor) return C_Int is
   begin
      return C_Int (Hostkit.Descriptors.Native_Value (Item));
   end To_Native;

   --------------
   -- Is_Valid --
   --------------

   function Is_Valid (Item : Process_Handle) return Boolean is
   begin
      return Item.Id > 0;
   end Is_Valid;

   ----------------
   -- Process_Id --
   ----------------

   function Process_Id (Item : Process_Handle) return Integer is
   begin
      return Integer (Item.Id);
   end Process_Id;

   --------------
   -- Group_Id --
   --------------

   function Group_Id (Item : Process_Handle) return Integer is
   begin
      return Integer (Item.Group);
   end Group_Id;

   ---------------------
   -- Decode_Status --
   ---------------------

   --  The wait status, taken apart. These are the W* macros from sys/wait.h,
   --  written out because a macro cannot be imported. The layout is the same on
   --  Linux and macOS: the low seven bits are the terminating signal, 0x7f in
   --  them means stopped rather than terminated, and the next eight are the
   --  exit code or the stopping signal. Only a resumed child is told apart
   --  differently on the two (Hostkit.Posix_Abi.Is_Continued).
   procedure Decode_Status (Raw : C_Int; Result : out Status) is
      Low     : constant C_Int := Raw mod 256;
      Signal_Bits : constant C_Int := Raw mod 128;
      High    : constant C_Int := (Raw / 256) mod 256;
      Decoded : Hostkit.Signals.Signal;
   begin
      Result := (State              => Wait_Lost,
                 Exit_Code          => -1,
                 Terminating_Signal => Hostkit.Signals.Signal_Terminate,
                 Signal_Known       => False,
                 Raw_Signal_Number  => 0);

      if Hostkit.Posix_Abi.Is_Continued (Raw) then
         --  WIFCONTINUED.
         Result.State := Wait_Continued;
         return;
      end if;

      if Low = 16#7F# then
         --  WIFSTOPPED: the low byte is exactly 0x7f and the stopping signal is
         --  in the next one.
         Result.State := Wait_Stopped;
         Result.Raw_Signal_Number := Integer (High);
         Result.Signal_Known :=
           Hostkit.Signals.From_Number (Integer (High), Decoded);

         if Result.Signal_Known then
            Result.Terminating_Signal := Decoded;
         end if;

         return;
      end if;

      if Signal_Bits = 0 then
         --  WIFEXITED.
         Result.State := Wait_Exited;
         Result.Exit_Code := Integer (High);
         return;
      end if;

      --  WIFSIGNALED. Reported as such rather than folded into an exit code:
      --  128 + signal is a shell's way of *printing* this, not the kernel's way
      --  of recording it, and a program is entitled to exit 139 on purpose.
      Result.State := Wait_Signalled;
      Result.Raw_Signal_Number := Integer (Signal_Bits);
      Result.Signal_Known :=
        Hostkit.Signals.From_Number (Integer (Signal_Bits), Decoded);

      if Result.Signal_Known then
         Result.Terminating_Signal := Decoded;
      end if;
   end Decode_Status;

   -----------------------
   -- Outcome_For_Errno --
   -----------------------

   function Outcome_For_Errno (Code : Integer) return Spawn_Outcome is
   begin
      case Code is
         when E_Noent | E_Notdir | E_Nametoolong | E_Loop => return Spawn_Not_Found;
         when E_Acces | E_Perm                            => return Spawn_Denied;
         when E_Isdir | E_Noexec                          => return Spawn_Not_Executable;
         when others                                      => return Spawn_Failed;
      end case;
   end Outcome_For_Errno;

   ------------------------
   -- Supports_Sessions --
   ------------------------

   --  A POSIX session is what setsid makes, and every process that is not
   --  already a session leader can make one.
   function Supports_Sessions return Boolean is (True);

   -----------
   -- Start --
   -----------

   function Start
     (Program      : String;
      Arguments    : String_Vectors.Vector;
      With_Options : Options;
      Item         : out Process_Handle) return Spawn_Outcome
   is
      Count     : constant Natural := Natural (Arguments.Length);
      Argv      : C_String_Array (0 .. Count + 1);
      Program_C : Interfaces.C.Strings.chars_ptr :=
        Interfaces.C.Strings.New_String (Program);

      --  The working directory, made a C string before the fork with everything
      --  else the child needs. Between fork and exec only async-signal-safe calls
      --  are allowed: another thread may have held the allocator's lock at the
      --  moment of the fork, and a child that allocates would then wait on it for
      --  ever.
      Dir_C     : Interfaces.C.Strings.chars_ptr := Interfaces.C.Strings.Null_Ptr;

      Env_Count : constant Natural := Natural (With_Options.Environment.Length);
      Envp      : C_String_Array (0 .. Env_Count);

      Report  : Hostkit.Descriptors.Pipe_Ends;
      Child   : C_Int;
      Result  : Spawn_Outcome := Spawn_Failed;

      procedure Free_Vectors;
      procedure Child_Side;

      ------------------
      -- Free_Vectors --
      ------------------

      procedure Free_Vectors is
      begin
         for Index in Argv'Range loop
            if Argv (Index) /= Interfaces.C.Strings.Null_Ptr then
               Interfaces.C.Strings.Free (Argv (Index));
            end if;
         end loop;

         for Index in Envp'Range loop
            if Envp (Index) /= Interfaces.C.Strings.Null_Ptr then
               Interfaces.C.Strings.Free (Envp (Index));
            end if;
         end loop;

         if Program_C /= Interfaces.C.Strings.Null_Ptr then
            Interfaces.C.Strings.Free (Program_C);
         end if;

         if Dir_C /= Interfaces.C.Strings.Null_Ptr then
            Interfaces.C.Strings.Free (Dir_C);
         end if;
      end Free_Vectors;

      ----------------
      -- Child_Side --
      ----------------

      --  Everything between the fork and the exec. Nothing here may return: on
      --  any failure it reports the reason down the pipe and _exits, because a
      --  return would leave two copies of the caller running. Nor may it
      --  allocate, or use anything of the Ada run-time that might: every string
      --  it needs was made before the fork.
      procedure Child_Side is
         Failure : aliased C_Int := 0;
         Ignored : C_Long;
         Unused  : C_Int;

         procedure Fail_Now;

         procedure Fail_Now is
         begin
            Failure := Errno;

            --  The parent distinguishes "exec failed, and here is why" from
            --  "exec succeeded" by whether anything arrives before the pipe
            --  closes. A short write here would be indistinguishable from
            --  success, but the write is four bytes into an empty pipe and
            --  cannot be short.
            Ignored := C_Write (To_Native (Report.Write_End),
                                Failure'Address,
                                C_Long (C_Int'Size / 8));
            Underscore_Exit (Exec_Failed_Status);
         end Fail_Now;

      begin
         --  A session of its own, and the terminal that goes with it, before
         --  anything else: setsid leaves the child with no controlling
         --  terminal at all, and the ioctl below is what gives it one. After
         --  this the child leads its own group as well, so the group work
         --  below is a confirmation rather than a change -- and tcsetpgrp
         --  starts working, since the terminal is now the child's own.
         if With_Options.Controlling_Terminal
            /= Hostkit.Descriptors.Invalid
         then
            --  setsid makes a session, a process group and a session leader in
            --  one step, and the ioctl gives that session the terminal. Its
            --  own group is then the terminal's foreground group already, so
            --  nothing below has to arrange either -- and nothing above may
            --  have: setsid *fails* for a process that is already a group
            --  leader, which is what the parent's half of the group race
            --  would have made this child. That is why the parent leaves a
            --  session alone.
            Unused := Setsid;
            Unused := Ioctl
              (To_Native (With_Options.Controlling_Terminal),
               TIOCSCTTY, System.Null_Address);

         else
            --  The child half of the group race. See the package header.
            case With_Options.Group is
               when Group_Inherit =>
                  null;
               when Group_New =>
                  Unused := Setpgid (0, 0);
               when Group_Join =>
                  Unused := Setpgid (0, C_Int (With_Options.Join_Group));
            end case;
         end if;

         --  Take the terminal, if this is a foreground job. Also done by the
         --  caller, for the same race.
         if With_Options.Foreground_Terminal /= Hostkit.Descriptors.Invalid
           and then With_Options.Group /= Group_Inherit
           and then With_Options.Controlling_Terminal
                    = Hostkit.Descriptors.Invalid
         then
            declare
               Group : constant C_Int :=
                 (if With_Options.Group = Group_New
                  then 0
                  else C_Int (With_Options.Join_Group));
            begin
               --  Group 0 means "my own", which after the setpgid above is this
               --  child. tcsetpgrp would raise SIGTTOU on a process that is not
               --  already in the foreground; the default disposition is restored
               --  below, after this, precisely so this call is not the one that
               --  stops us.
               Unused := Tcsetpgrp (To_Native (With_Options.Foreground_Terminal),
                                    (if Group = 0 then Getpgrp else Group));
            end;
         end if;

         --  Standard streams, before the signal reset: a failure here still has
         --  a working pipe to report down.
         if With_Options.Input /= Hostkit.Descriptors.Invalid
           and then not Hostkit.Descriptors.Assign
                          (With_Options.Input, Hostkit.Descriptors.Stream_Input)
         then
            Fail_Now;
         end if;

         if With_Options.Output /= Hostkit.Descriptors.Invalid
           and then not Hostkit.Descriptors.Assign
                          (With_Options.Output, Hostkit.Descriptors.Stream_Output)
         then
            Fail_Now;
         end if;

         if With_Options.Error_Output /= Hostkit.Descriptors.Invalid
           and then not Hostkit.Descriptors.Assign
                          (With_Options.Error_Output, Hostkit.Descriptors.Stream_Error)
         then
            Fail_Now;
         end if;

         if Dir_C /= Interfaces.C.Strings.Null_Ptr and then Chdir (Dir_C) /= 0 then
            Fail_Now;
         end if;

         --  Signal dispositions back to the host default, and the mask with
         --  them. A child that inherits the shell's ignored SIGINT is a
         --  foreground program Ctrl-C cannot stop; one that inherits a blocked
         --  SIGINT is the same program with no way to tell.
         if With_Options.Reset_Signals then
            declare
               Empty   : aliased Signal_Set := [others => 0];
               Ignored : C_Int;
            begin
               Ignored := Sigemptyset (Empty'Address);
               Ignored := Sigprocmask
                 (SIG_SETMASK, Empty'Address, System.Null_Address);
            end;
         end if;

         if With_Options.Reset_Signals then
            for Item in Hostkit.Signals.Signal loop
               if Item /= Hostkit.Signals.Signal_Kill
                 and then Item /= Hostkit.Signals.Signal_Stop
               then
                  declare
                     Ignored_Handler : System.Address;
                  begin
                     Ignored_Handler :=
                       C_Signal (C_Int (Hostkit.Signals.Number (Item)), SIG_DFL);
                  end;
               end if;
            end loop;
         end if;

         if With_Options.Replace_Environment then
            declare
               --  The environment pointer itself, wherever this host keeps it.
               Slot : System.Address
                 with Import => True, Address => Hostkit.Posix_Abi.Environment_Slot;
            begin
               Slot := Envp (Envp'First)'Address;
            end;
         end if;

         Unused := Execvp (Program_C, Argv (Argv'First)'Address);

         --  Only reachable when exec failed.
         Fail_Now;
      end Child_Side;

   begin
      Item := Invalid_Process;

      --  The channel the child reports an exec failure down. Both ends are
      --  close-on-exec, which is the mechanism: a successful exec closes the
      --  write end and the parent's read returns end-of-file.
      if not Hostkit.Descriptors.Create_Pipe (Report) then
         Interfaces.C.Strings.Free (Program_C);
         return Spawn_Failed;
      end if;

      Argv (0) := Interfaces.C.Strings.New_String (Program);
      for Index in 1 .. Count loop
         Argv (Index) :=
           Interfaces.C.Strings.New_String (To_String (Arguments.Element (Index)));
      end loop;
      Argv (Count + 1) := Interfaces.C.Strings.Null_Ptr;

      for Index in 1 .. Env_Count loop
         Envp (Index - 1) :=
           Interfaces.C.Strings.New_String
             (To_String (With_Options.Environment.Element (Index)));
      end loop;
      Envp (Env_Count) := Interfaces.C.Strings.Null_Ptr;

      if With_Options.Working_Directory /= Null_Unbounded_String then
         Dir_C := Interfaces.C.Strings.New_String (To_String (With_Options.Working_Directory));
      end if;

      Child := Fork;

      if Child < 0 then
         Free_Vectors;
         Hostkit.Descriptors.Close (Report.Read_End);
         Hostkit.Descriptors.Close (Report.Write_End);
         return Spawn_Failed;
      end if;

      if Child = 0 then
         Hostkit.Descriptors.Close (Report.Read_End);
         Child_Side;
         Underscore_Exit (Exec_Failed_Status);
      end if;

      --  The parent.
      Hostkit.Descriptors.Close (Report.Write_End);

      --  The parent half of the group race -- unless the child is making a
      --  session, in which case there is no race and the parent must keep out
      --  of it: a child that is already a group leader cannot call setsid.
      declare
         Unused : C_Int;
      begin
         if With_Options.Controlling_Terminal /= Hostkit.Descriptors.Invalid
         then
            Item.Group := Interfaces.Integer_64 (Child);

         else
            case With_Options.Group is
               when Group_Inherit =>
                  Item.Group := -1;
               when Group_New =>
                  Unused := Setpgid (Child, Child);
                  Item.Group := Interfaces.Integer_64 (Child);
               when Group_Join =>
                  Unused := Setpgid (Child, C_Int (With_Options.Join_Group));
                  Item.Group :=
                    Interfaces.Integer_64 (With_Options.Join_Group);
            end case;
         end if;
      end;

      --  Did it exec, or did it fail? End-of-file means the pipe closed
      --  untouched, which only an exec does. A read a signal interrupted has not
      --  heard yet, so it is asked again; one that failed for any other reason
      --  cannot say the exec succeeded, so it is not taken to.
      declare
         Reported : aliased C_Int := 0;
         Got      : C_Long;
      begin
         loop
            Got := C_Read (To_Native (Report.Read_End),
                           Reported'Address,
                           C_Long (C_Int'Size / 8));
            exit when Got >= 0 or else Errno /= E_Intr;
         end loop;

         Hostkit.Descriptors.Close (Report.Read_End);

         if Got /= 0 then
            --  It failed, or there is no telling whether it did. Reap the child
            --  so it does not become a zombie -- after stopping it, when it may
            --  have exec'd after all and be running a program nobody tracks --
            --  then report why in the caller's terms.
            declare
               Ignored : C_Int;
               Discard : aliased C_Int := 0;
            begin
               if Got < 0 then
                  Ignored := Kill (Child, SIGKILL);
               end if;

               Ignored := Waitpid_Retrying (Child, Discard'Address, 0);
            end;

            Result := (if Got > 0 then Outcome_For_Errno (Integer (Reported)) else Spawn_Failed);
            Item := Invalid_Process;
         else
            Item.Id := Interfaces.Integer_64 (Child);
            Result := Spawn_Ok;
         end if;
      end;

      Free_Vectors;
      return Result;
   end Start;

   ----------
   -- Wait --
   ----------

   function Observe_Exit (Item : Process_Handle; Exited : out Boolean) return Boolean is
      --  Both supported 64-bit POSIX ABIs fit siginfo_t in 128 bytes and
      --  require long alignment. Read are si_pid, whose offset is host-specific,
      --  and si_code, which is the third word on both: why the child is reported.
      type Wait_Info is array (0 .. 31) of aliased C_Int
        with Convention => C, Alignment => Interfaces.C.long'Alignment;
      function Waitid (Kind : C_Int; Id : Interfaces.C.unsigned; Info : System.Address; Flags : C_Int) return C_Int
        with Import => True, Convention => C, External_Name => "waitid";
      Siginfo_Code_Index : constant := 2;
      Cld_Exited : constant := 1;
      Cld_Killed : constant := 2;
      Cld_Dumped : constant := 3;
      Info : aliased Wait_Info := [others => 0];
      Answer : C_Int;
   begin
      Exited := False;
      if not Is_Valid (Item) then
         return False;
      end if;
      loop
         Answer := Waitid
           (1, Interfaces.C.unsigned (Item.Id), Info'Address,
            WNOHANG + Hostkit.Posix_Abi.WEXITED + Hostkit.Posix_Abi.WNOWAIT);
         exit when Answer >= 0 or else Errno /= E_Intr;
      end loop;
      if Answer /= 0 then
         return False;
      end if;
      --  macOS reports a stopped child too, though only ended ones are asked for.
      Exited := Info (Hostkit.Posix_Abi.Siginfo_Pid_Index) = C_Int (Item.Id)
        and then Info (Siginfo_Code_Index) in Cld_Exited | Cld_Killed | Cld_Dumped;
      return True;
   end Observe_Exit;

   function Wait
     (Item   : Process_Handle;
      Mode   : Wait_Mode;
      Result : out Status) return Boolean
   is
      Raw       : aliased C_Int := 0;
      Options_C : constant C_Int :=
        (if Mode = Wait_Poll then WNOHANG else 0) + WUNTRACED + WCONTINUED;
      Collected : C_Int;
   begin
      Result := (State              => Wait_Running,
                 Exit_Code          => -1,
                 Terminating_Signal => Hostkit.Signals.Signal_Terminate,
                 Signal_Known       => False,
                 Raw_Signal_Number  => 0);

      if not Is_Valid (Item) then
         return False;
      end if;

      Collected := Waitpid_Retrying (C_Int (Item.Id), Raw'Address, Options_C);

      if Collected = C_Int (Item.Id) then
         Decode_Status (Raw, Result);
         return True;
      end if;

      if Collected = 0 then
         --  Polling, and it has not changed state.
         Result.State := Wait_Running;
         return True;
      end if;

      --  Negative: no such child. Either it never existed or something outside
      --  this crate reaped it (Hostkit.Process.Launch collects only its own).
      Result.State := Wait_Lost;
      return True;
   end Wait;

   --------------
   -- Wait_Any --
   --------------

   function Wait_Any
     (Mode   : Wait_Mode;
      Which  : out Process_Handle;
      Result : out Status) return Boolean
   is
      Raw       : aliased C_Int := 0;
      Options_C : constant C_Int :=
        (if Mode = Wait_Poll then WNOHANG else 0) + WUNTRACED + WCONTINUED;
      Collected : C_Int;
   begin
      Which  := Invalid_Process;
      Result := (State              => Wait_Running,
                 Exit_Code          => -1,
                 Terminating_Signal => Hostkit.Signals.Signal_Terminate,
                 Signal_Known       => False,
                 Raw_Signal_Number  => 0);

      Collected := Waitpid_Retrying (-1, Raw'Address, Options_C);

      if Collected > 0 then
         Which.Id := Interfaces.Integer_64 (Collected);
         Decode_Status (Raw, Result);
         return True;
      end if;

      --  Zero means children exist but none has news; negative means there are
      --  none at all. Neither is something to report.
      return False;
   end Wait_Any;

   procedure Release (Item : in out Process_Handle) is
   begin
      --  waitpid already released the kernel child identity; invalidate its number.
      Item := Invalid_Process;
   end Release;

end Hostkit.Spawn;
