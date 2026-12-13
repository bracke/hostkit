--  Standard streams for a windowed program on Windows.
--
--  A program built for Windows' console subsystem -- GNAT's default -- gets a
--  console window of its own whenever it is started from Explorer, the Start
--  menu or a shortcut, open beside its real window for as long as it runs.
--  Built for the GUI subsystem instead (linked with -mwindows), it gets none,
--  and nothing flashes. What it loses is its standard streams: started from a
--  shell without redirection, a GUI program's standard input, output and error
--  have no handle at all, so --help, --version and error messages would go
--  nowhere -- or fail.
--
--  Linux and macOS have neither subsystem nor console windows: a program has a
--  terminal only if whoever started it gave it one.
package Hostkit.Console is

   --  Give a GUI-subsystem program's standard streams somewhere to go. Call it
   --  first thing in such a program's main.
   --
   --  On Windows, each of standard output and error that has no handle is
   --  connected to the console of the process that started this one
   --  (AttachConsole with ATTACH_PARENT_PROCESS, then the stream reopened on
   --  CONOUT$), so text reaches the shell the program was run from; when there
   --  is none to attach to -- started from Explorer or the Start menu -- it is
   --  reopened on the null device (NUL) instead, so writes succeed and go
   --  nowhere. Standard input without a handle is reopened on NUL: the shell
   --  keeps its keyboard. A stream that already has a handle -- redirected to a
   --  file or a pipe, or a console-subsystem program's console -- is left as it
   --  is, so calling this in a console program changes nothing.
   --
   --  The shell does not wait for a GUI program: cmd and PowerShell show their
   --  prompt again at once, so text the program prints lands after it, and its
   --  exit status is not the shell's. A shell that waits for every child (bash,
   --  or `start /wait`) sees both as usual.
   --
   --  On Linux and macOS it does nothing.
   procedure Attach_To_Parent_Console;

end Hostkit.Console;
