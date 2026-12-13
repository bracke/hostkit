--  The console window a program was given without asking for one.
--
--  Windows gives every program built for its console subsystem -- which is
--  what GNAT builds by default, and what a program that prints --help needs to
--  be -- a console. Started from a shell (cmd, PowerShell, Windows Terminal),
--  it shares the shell's. Started from Explorer, the Start menu or a shortcut,
--  it gets a new console window of its own, which stays open beside the
--  program's real window for as long as it runs and closes it when closed.
--
--  Linux and macOS create no console for a program: it has a terminal only if
--  whoever started it gave it one, and a desktop launch gives none.
package Hostkit.Console is

   --  Give up a console window that this program alone is attached to, so a
   --  windowed program started from the desktop leaves no console window
   --  behind it. Call it first thing in such a program's main.
   --
   --  On Windows, when GetConsoleProcessList reports this process as the only
   --  one on its console, FreeConsole detaches it and the window closes; then
   --  each of standard input, output and error that was the console is
   --  reopened on the null device (NUL), so a later write -- a message to
   --  standard error, say -- succeeds and goes nowhere rather than failing on
   --  a handle that no longer exists. One redirected to a file or a pipe is
   --  left as it is. A console
   --  shared with a shell or another process is kept, so --help, --version and
   --  errors still reach the shell that started the program. The window still
   --  shows briefly at start: Windows opens it before the program runs, and
   --  only a GUI-subsystem build avoids that, at the price of printing nothing
   --  to the shell that started it.
   --
   --  On Linux and macOS it does nothing: there is no console to give up.
   procedure Release_Unshared_Console;

end Hostkit.Console;
