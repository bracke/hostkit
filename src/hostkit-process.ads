with Hostkit.Metadata;

--  Starting other programs.
--
--  Two constraints shaped all of this, and both are easy to get wrong:
--
--  A detached launch must not be done by asking a shell to background the process --
--  "( ... & )", "start "" /b". That is what it used to mean, purely because the spawn
--  underneath blocks and something had to make it return. It bought a cross-platform
--  quoting problem in the path of every launch, it hung on Windows, and the exit
--  status it reported was the wrapper shell's: the shell exited zero having
--  successfully backgrounded a program that then went on to fail.
--
--  And nothing here waits on a launched program. Detached-child housekeeping
--  uses only nonblocking host calls, so quitting while the editor is still open
--  cannot hold up application exit.
package Hostkit.Process is

   --  Start Program with these arguments and return at once.
   --
   --  Fire-and-forget: there is no exit status, and the caller is told only whether
   --  the launch began. A program a user opens something in may run for hours, so
   --  there is nothing to wait for and none is offered.
   --
   --  Arguments go to the operating system as a vector, so a filename containing a
   --  space, a quote or a semicolon is just a filename.
   --  End this process now, without unwinding anything.
   --
   --  For the one failure a program cannot clean up after: its output has gone.
   --  Ada's own way out runs finalization on the way, and finalization closes
   --  the standard files -- which flushes them, which fails again, which raises
   --  inside a finalizer. That becomes PROGRAM_ERROR and a stack trace, printed
   --  on the stream that already refused everything else, and a caller that had
   --  carefully said nothing has said fifteen lines of addresses instead.
   --
   --  So this does not return and does not unwind: the status is handed to the
   --  host and the process stops. Anything a caller must do before that -- a
   --  file to close, a lock to give up -- it does first, because nothing here
   --  will do it afterwards.
   --
   --  @param Status What to exit with.
   procedure End_Now (Status : Integer) with No_Return;

   function Launch
     (Program   : String;
      Arguments : String_Vectors.Vector)
      return Boolean;

   --  Launch, with the program started in Working_Directory: what a desktop
   --  entry's Path= asks for. The directory is set in the child, so this
   --  process's own stays where it is. An empty Working_Directory is Launch.
   --
   --  @param Program The program: a path, or a name to find on PATH.
   --  @param Arguments Its arguments, not including the program name itself.
   --  @param Working_Directory Where the program starts.
   --  @return Whether it started.
   function Launch
     (Program           : String;
      Arguments         : String_Vectors.Vector;
      Working_Directory : String)
      return Boolean;

   --  Become this program: replace the running image, keeping the process.
   --
   --  What a shell's `exec` does, and the reason it is a different thing from
   --  starting a program and waiting: the process id, the open descriptors,
   --  the terminal's foreground group and whatever is waiting for this process
   --  all stay pointed at the program that takes over. A launcher that started
   --  a child and exited with its status would look the same from the outside
   --  and be wrong in every one of those ways.
   --
   --  Never returns when it works: there is nothing to return to, because this
   --  program has stopped existing. False means the host refused -- no such
   --  program, not executable, or a host with no way to do this at all.
   --
   --  Windows has no such call. CreateProcess makes a *new* process, so
   --  anything built on it changes the process id and leaves the original
   --  either waiting or gone -- which is precisely what a caller using this is
   --  trying to avoid. So it refuses there rather than pretending, and a
   --  consumer says so to its user.
   --
   --  The environment is this process's own, which is what a replacement
   --  means: a caller that wants a different one sets it before calling.
   --
   --  @param Program The program to become; a path, or a name to look up on
   --         the search path.
   --  @param Arguments What it is given, not counting its own name.
   --  @return False, always, and only when the replacement did not happen.
   function Become
     (Program   : String;
      Arguments : String_Vectors.Vector)
      return Boolean;

   --  Run Program to completion and report its exit status. For a short-lived helper,
   --  where the status is the point.
   --  Where this host would find Program, or "" when it would not find it.
   --
   --  Run and Run_Captured take a path, not a name: the spawn underneath them
   --  does not search PATH, and a name it cannot resolve fails in a way that
   --  looks exactly like a program that ran and returned non-zero. Resolve
   --  first and the two are distinguishable.
   --
   --  Windows is why this is not a PATH split of the caller's own: a name there
   --  matches with any of the PATHEXT suffixes, and "setfacl" may be
   --  "setfacl.exe".
   function Locate (Program : String) return String;

   --  Whether Program names something this host will run: a path (it holds
   --  a separator) must be a regular file Fs.Is_Executable accepts -- GNAT's
   --  own check says yes to a directory on Windows -- and a bare name must be
   --  found by Locate. What a desktop entry's TryExec and an open action ask.
   --
   --  @param Program A path or a program name.
   --  @return True when it can be started.
   function Is_Runnable (Program : String) return Boolean;

   function Run
     (Program     : String;
      Arguments   : String_Vectors.Vector;
      Exit_Status : out Integer)
      return Boolean;

   --  Run Command through the host's shell -- see Hostkit.Shell for what that means
   --  and how it is quoted. That is Shell.Executable: /bin/sh on POSIX, whatever the
   --  user's SHELL, since the command is quoted for sh; cmd on Windows, started as
   --  "cmd /V:OFF /S /C", so delayed expansion cannot read !NAME! in it either.
   --
   --  An empty Command -- what Shell.Command_Line gives for an argument the shell
   --  would change -- is refused: False, and nothing runs.
   --
   --  @param Command The command line, already quoted as the shell expects.
   --  @param Wait True to run it to completion, False to start it and return.
   --  @param Exit_Status The exit status when Wait, else -1.
   function Run_Shell_Command
     (Command     : String;
      Wait        : Boolean;
      Exit_Status : out Integer)
      return Boolean;

   --  Ask a process we are not waiting on to stop -- one whose id we were given, rather
   --  than one we are inside Run_Captured for. A user cancelling a build needs this.
   --
   --  POSIX sends SIGTERM. Windows has no signal to send: it opens the process and
   --  terminates it, which is the only way to say it there.
   --
   --  @return True when the request reached the process.
   function Request_Stop (Process_Id : Integer) return Boolean;

   --  Whether a process on this machine is there, as far as the host can say.
   type Presence is (Present, Absent, Unknown);

   --  Whether a process on this machine, by id, is still there -- one we did not start
   --  and cannot wait on, such as the holder of a lock or a lease that may have died.
   --
   --  POSIX asks with signal 0, which delivers nothing: success, or EPERM (there, and not
   --  ours to signal), is Present; ESRCH is Absent. Windows opens the process for its exit
   --  code: STILL_ACTIVE or access denied is Present, ERROR_INVALID_PARAMETER (no such
   --  process) is Absent.
   --
   --  @return Unknown whenever the host did not say -- an error other than those, a host
   --    that cannot ask, an id that is no process id. What an unknown means is the
   --    caller's to decide.
   function Presence_Of (Process_Id : Integer) return Presence;

   --  What tells this process apart from a later one given the same id: a
   --  process id is reused once its process is gone, and "a process with
   --  that id is there" is not "the one recorded is there".
   --
   --  Linux: the boot's id and the process's start time, from
   --  /proc/sys/kernel/random/boot_id and /proc/PID/stat -- the same two
   --  for one process for its whole life, and never for another.
   --
   --  @return The identity, to be recorded with the id and compared before
   --    a recorded process is taken to be the one there; "" where the host
   --    cannot say -- another host, no such process, a file that would not
   --    read. Unknown is not the same process: a caller that would signal
   --    on it must not.
   function Identity_Of (Process_Id : Integer) return String;

   type Wait_Outcome is (Wait_Ready, Wait_Timed_Out, Wait_Error);

   --  Wait until a file descriptor -- a subprocess's stdio pipe, typically -- is ready to be
   --  read or written, or a deadline passes. Without this a reader hangs for ever on a helper
   --  that has stopped talking.
   --
   --  POSIX polls the descriptor. Windows cannot: a pipe descriptor is not a socket, and poll
   --  and select are for sockets there. It looks at the pipe directly instead -- whether there
   --  are bytes waiting -- which is what "ready to read" actually means. Write readiness it
   --  reports at once, as a pipe write to a helper rarely blocks and there is no cheap way to
   --  ask.
   --
   --  @param FD The descriptor, as GNAT.OS_Lib hands it out.
   --  @param For_Write True to wait for writability, False for readability.
   --  @param Timeout_MS Milliseconds to wait; a negative value waits indefinitely.
   function Wait_FD
     (FD         : Integer;
      For_Write  : Boolean;
      Timeout_MS : Integer)
      return Wait_Outcome;

   --  Which process-control body is compiled in. Hostkit is the one thing that knows,
   --  because it is the one thing with a body per host.
   function Native_Backend_Label return String;

   --  The numeric user id for the current process when the host exposes one.
   --  POSIX returns getuid(); hosts without a uid concept return False.
   --  False, too, for an id past Natural'Last (NFS's nobody, 4294967294, or
   --  an idmapped mount's): ask Current_User_Account for every id.
   function Current_User_Id (User_Id : out Natural) return Boolean;

   --  The numeric user id for the current process, every 32-bit value.
   --  POSIX returns getuid(); hosts without a uid concept return False.
   function Current_User_Account (User_Id : out Hostkit.Metadata.Account_Id) return Boolean;

   type Group_Id_List is array (Positive range <>) of Natural;

   --  The numeric primary group id for the current process when the host exposes one.
   --  POSIX returns getgid(); hosts without a gid concept return False.
   --  False, too, for an id past Natural'Last: see Current_Group_Account.
   function Current_Group_Id (Group_Id : out Natural) return Boolean;

   --  The numeric primary group id for the current process, every 32-bit value.
   function Current_Group_Account (Group_Id : out Hostkit.Metadata.Account_Id) return Boolean;

   --  Supplementary group ids for the current process. Groups is caller-owned
   --  bounded storage; Last is the number of entries written, or zero on failure.
   function Current_Supplementary_Group_Ids
     (Groups : out Group_Id_List;
      Last   : out Natural)
      return Boolean;

   --  Primary and supplementary group ids for a named user. The primary group
   --  appears first when the host can provide it; duplicates are suppressed by
   --  the native body where the host reports them.
   function User_Group_Ids
     (User_Name : String;
      Groups    : out Group_Id_List;
      Last      : out Natural)
      return Boolean;

   --  Read one inherited environment value from the host process. Missing
   --  variables return False; present empty variables return True with an empty
   --  value. Hostkit owns this so consumers do not probe process environment
   --  directly for host integration.
   --
   --  On Windows a present empty variable is not a thing that exists: setting
   --  one to "" removes it, so this answers False where a POSIX host answers
   --  True with an empty value. That is the host's rule rather than this
   --  crate's, and a consumer that needs to tell "set to nothing" from "not
   --  set" has to carry the distinction itself -- there is nowhere on that host
   --  to keep it.
   function Environment_Value
     (Name  : String;
      Value : out UString)
      return Boolean;

   --  What became of a process we ran and waited for.
   type Process_Outcome is record
      Started     : Boolean := False;
      Timed_Out   : Boolean := False;
      Exit_Status : Integer := -1;
   end record;

   --  Asked periodically while waiting. Returning True kills the process, the same way a
   --  timeout does. Null means nothing can cancel it.
   type Cancel_Check is access function return Boolean;

   --  Called periodically while waiting, so a caller can do something with the output as
   --  it arrives rather than only once the program has finished. A build that streams its
   --  progress needs this; without it the output appears all at once, at the end.
   type Poll_Hook is access procedure;

   --  Called once, with the operating system's process id, as soon as the program starts.
   --  A caller that shows or tracks a running job needs the id to talk about it.
   type Started_Hook is access procedure (Process_Id : Integer);

   --  Run a program to completion, with its output captured to files, under a deadline.
   --
   --  This is what a tool runner needs and Run does not give it: somewhere for the
   --  output to go, a directory to run in, and a way to stop waiting. A compiler invoked
   --  on a bad day does not return, and a caller that cannot give up on it is stuck.
   --
   --  On a deadline or a cancellation the process is asked to stop and then made to: on
   --  POSIX, SIGTERM and then SIGKILL; on Windows, TerminateProcess.
   --
   --  @param Program The program to run; looked up on PATH if it is not a path.
   --  @param Arguments Its arguments, as a vector -- never a command line, so a filename
   --                   containing a space or a quote is just a filename.
   --  @param Working_Directory Where to run it; the current directory when empty.
   --  @param Stdin_Path File to feed the program on standard input; it reads the
   --                    caller's own standard input when empty. A program that
   --                    asks for a secret this way is the reason it is here: there
   --                    is no other way to answer one without a terminal. A path
   --                    that cannot be opened fails the launch rather than falling
   --                    back to the caller's input -- silently handing a password
   --                    prompt the caller's terminal is how a test hangs for ever.
   --  @param Stdout_Path File to capture standard output into; inherited when empty.
   --  @param Stderr_Path File to capture standard error into; inherited when empty.
   --  @param Timeout_Ms How long to wait before killing it; 0 waits indefinitely.
   --  @param Cancelled Asked while waiting; True kills the process.
   --  @param Whole_Group Start the program as a process group of its own, and
   --                     on a deadline or a cancellation stop the whole group:
   --                     what it started itself -- a shell's children -- ends
   --                     with it. On POSIX a process group, on Windows a
   --                     job; where neither can be made, the program alone.
   --                     On POSIX its standard input should then be a file:
   --                     a group not in the terminal's foreground cannot
   --                     read it. On Linux and Windows what the program
   --                     left running ends when it ends, and the program
   --                     is also killed when the caller dies, whatever
   --                     kills it -- on Windows by a job that ends what is
   --                     in it when its last handle closes; elsewhere they
   --                     run on until they end.
   --  @param Clean_Wrapper With Whole_Group, start the shell that stands
   --                       for the group with no environment but PATH, the
   --                       program with what the shell gives it: for a
   --                       caller that passes the program what it may have
   --                       itself (env -i), so that the shell, the
   --                       program's parent, carries nothing else of the
   --                       caller's. The caller's own environment is not
   --                       hidden by it: a program under the same user can
   --                       read /proc/<caller>/environ unless the caller is
   --                       not dumpable or the program runs in a process
   --                       namespace of its own. Linux; elsewhere there is
   --                       no such shell, and it is ignored.
   --  @param Empty_Environment Start the program with no environment at all.
   --                           Program is then its path, as there is no PATH
   --                           to find it by. On POSIX /usr/bin/env -i
   --                           starts it, so a path with a '=' in it, which
   --                           env would take for a variable, is not
   --                           started; on Windows it is given an empty
   --                           environment block.
   --  @return What became of it. Timed_Out says the deadline (or a cancellation) ended it,
   --          rather than the program deciding to stop.
   function Run_Captured
     (Program           : String;
      Arguments         : String_Vectors.Vector;
      Working_Directory : String := "";
      Stdin_Path        : String := "";
      Stdout_Path       : String := "";
      Stderr_Path       : String := "";
      Timeout_Ms        : Natural := 0;
      Cancelled         : Cancel_Check := null;
      Poll              : Poll_Hook := null;
      Started           : Started_Hook := null;
      Whole_Group       : Boolean := False;
      Clean_Wrapper     : Boolean := False;
      Empty_Environment : Boolean := False)
      return Process_Outcome;

   --  Start whatever the host thinks this path is: a document in its default
   --  application, a Start Menu shortcut, an application bundle.
   --
   --  This is not "run a program". It is what a double-click does, and it is the only
   --  way in on Windows for a thing whose path contains spaces: a quoted command line
   --  cannot be got to cmd through an argument vector, because the C runtime escapes
   --  the quotes on the way and cmd then strips the ones it finds. ShellExecuteW takes
   --  the path itself, and nothing quotes or parses anything.
   function Open_Native (Path : String) return Boolean;

   --  What became of Open_Native_Outcome.
   type Open_Outcome is
     (
      --  The host started whatever opens Path.
      Opened,

      --  The host could not open it: nothing handles it, or the launch failed.
      Open_Failed,

      --  Windows only: the shell takes no path past 259 characters, and Path
      --  has no short (8.3) form that fits -- short names are disabled on its
      --  volume. Nothing was started; a caller says the path is too long
      --  rather than that opening failed.
      Open_Path_Too_Long);

   --  Open_Native, saying why it did not open. On Windows a path the shell
   --  cannot take goes by its short (8.3) form, to the command its type is
   --  associated with where there is one, else to ShellExecuteW.
   --
   --  @param Path What to open.
   --  @return Opened exactly when Open_Native would return True.
   function Open_Native_Outcome (Path : String) return Open_Outcome;

   --  The command line that opens a file in this host's default application
   --  for it, for a caller that keeps opening as a command it can show and
   --  run. Path_Token stands for the file in Arguments; Mime_Type, where
   --  known, picks the application on Linux.
   --
   --  Windows: cmd (COMSPEC, else cmd on PATH) /c start "" <file>. macOS:
   --  open <file>, where open is on PATH. Linux: a sh script that asks
   --  xdg-mime for the type's desktop entry and launches it with gio or
   --  gtk-launch, else xdg-open -- where xdg-open or gio is on PATH. False
   --  where the host has no such command: then there is no default, which
   --  is not the same as a default that does nothing.
   --
   --  @param Mime_Type The file's type, or "".
   --  @param Path_Token What stands for the file in Arguments.
   --  @param Program The program to run.
   --  @param Arguments Its arguments.
   --  @return True when the host has a default opener.
   function Default_Opener
     (Mime_Type  : String;
      Path_Token : String;
      Program    : out UString;
      Arguments  : out String_Vectors.Vector)
      return Boolean;

   --  The host's opener as a settings file keeps it: a command named, not
   --  located -- no machine's absolute paths, nothing looked up -- that
   --  opens Path_Token with its default application. Windows: cmd /c start
   --  "" <file>. macOS: open <file>. Elsewhere: xdg-open <file>.
   --
   --  @param Path_Token What stands for the file in Arguments.
   --  @param Program The program to run.
   --  @param Arguments Its arguments.
   procedure Portable_Default_Opener
     (Path_Token : String;
      Program    : out UString;
      Arguments  : out String_Vectors.Vector);

   --  Whether Program and Arguments are the Windows opener's shape, cmd /c
   --  start "" <file>, by name or by cmd.exe's path, as Default_Opener and
   --  Portable_Default_Opener give it. cmd parses that line again, so a file
   --  named x&calc would also run calc and %VAR% expands inside quotes: a
   --  caller opens the file with Open_Native instead. False on other hosts.
   --
   --  @param Program The program a command runs.
   --  @param Arguments Its arguments.
   --  @return True for the Windows opener's shape on Windows.
   function Is_Shell_Start
     (Program   : String;
      Arguments : String_Vectors.Vector)
      return Boolean;

   --  Is_Shell_Start's shape test alone, on any host: cmd or cmd.exe (by
   --  name or path, any case), then /c, start, an empty title and a file.
   --
   --  @param Program The program a command runs.
   --  @param Arguments Its arguments.
   --  @return True for the shape.
   function Has_Shell_Start_Shape
     (Program   : String;
      Arguments : String_Vectors.Vector)
      return Boolean;

   --  Is_Shell_Start, and the file the command opens: what a caller hands
   --  Open_Native (or Open_Native_Outcome) in place of running the command,
   --  without knowing the shape's argument positions.
   --
   --  @param Program The program a command runs.
   --  @param Arguments Its arguments.
   --  @param Path The file it opens; "" when the result is False.
   --  @return True for the Windows opener's shape on Windows.
   function Shell_Start_Target
     (Program   : String;
      Arguments : String_Vectors.Vector;
      Path      : out UString)
      return Boolean;

   --  Has_Shell_Start_Shape, and the file the command opens, on any host.
   --
   --  @param Program The program a command runs.
   --  @param Arguments Its arguments.
   --  @param Path The file it opens; "" when the result is False.
   --  @return True for the shape.
   function Has_Shell_Start_Shape
     (Program   : String;
      Arguments : String_Vectors.Vector;
      Path      : out UString)
      return Boolean;

   --  The terminal to open a folder in. TERMINAL first, when it names a
   --  program this host runs (a name there it cannot run is ignored, not
   --  launched); else the first the host has of its usual ones: on Linux the
   --  Debian alternatives shim, the desktops' own, then standalone ones down
   --  to xterm; on Windows Windows Terminal, PowerShell 7, Windows
   --  PowerShell, cmd; on macOS `open` (which starts Terminal.app).
   --
   --  @return The terminal's program, or "" when the host has none.
   function Default_Terminal return String;

   --  The shell command line (for Shell.Executable) that opens Terminal, as
   --  Default_Terminal names it, in Directory. Most terminals take the
   --  directory they are started in; Windows Terminal is told it (-d), and
   --  on macOS `open -a Terminal` is handed it.
   --
   --  @param Terminal The terminal's program.
   --  @param Directory The folder to open it in.
   --  @return The command line, quoted for the host's shell; "" when the shell
   --    cannot be handed Terminal or Directory unchanged (Shell.Quote refuses
   --    it -- a % in a Windows path), which Run_Shell_Command then refuses.
   function Terminal_Command (Terminal : String; Directory : String) return String;

   --  The arguments that hand a program to Terminal to run, put before the
   --  program and its own arguments: what a desktop entry's Terminal=true
   --  needs. Terminal is matched by its program name alone -- no folder, no
   --  ".exe", any case -- so a full path names the same terminal.
   --
   --  "-e" for xterm's family (x-terminal-emulator, xterm, uxterm, konsole,
   --  alacritty, urxvt, rxvt, ghostty, tilix, terminology, st, lxterminal,
   --  qterminal); "-x" for xfce4-terminal, terminator, mate-terminal and
   --  sakura, whose "-e" takes one string for a shell; "--" for
   --  gnome-terminal, kgx, ptyxis and foot; "start --" for wezterm; nothing
   --  for kitty and Windows Terminal (wt), which run what follows their
   --  options; "/k" for cmd.
   --
   --  A terminal not listed is handed "-e" on a POSIX host, the convention
   --  xterm set and nearly every X and Wayland terminal follows; on Windows,
   --  which has no such convention, it is refused. PowerShell (pwsh,
   --  powershell), macOS's `open` and the command-line shells (sh, bash,
   --  dash, zsh, fish, ksh, mksh, csh, tcsh, nu) are refused on every host:
   --  they cannot be handed a program and its arguments this way.
   --
   --  @param Terminal The terminal's program, as Default_Terminal names it.
   --  @param Prefix The arguments before the program; empty when False.
   --  @return Whether Terminal can be handed a program this way.
   function Terminal_Program_Prefix
     (Terminal : String;
      Prefix   : out String_Vectors.Vector)
      return Boolean;

end Hostkit.Process;
