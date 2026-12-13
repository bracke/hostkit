with Interfaces.C_Streams;
with System;

with Hostkit.Win32;

--  Windows: a console the program alone is attached to is one Windows opened
--  for it (Explorer, the Start menu, a shortcut); detach from it, which closes
--  its window, and send the standard streams to NUL.
package body Hostkit.Console is

   use type Hostkit.Win32.DWORD;
   use type Hostkit.Win32.BOOL;

   --  GetConsoleProcessList: how many processes are attached to this
   --  process's console, 0 when it has none. At most Count of their ids are
   --  written to List; the count returned is the true number either way.
   function Get_Console_Process_List
     (List  : System.Address;
      Count : Hostkit.Win32.DWORD)
      return Hostkit.Win32.DWORD
     with Import, Convention => Stdcall, External_Name => "GetConsoleProcessList";

   --  FreeConsole: detach this process from its console. Nonzero on success.
   function Free_Console return Hostkit.Win32.BOOL
     with Import, Convention => Stdcall, External_Name => "FreeConsole";

   procedure Release_Unshared_Console is
      type Process_Ids is array (1 .. 2) of Hostkit.Win32.DWORD with Convention => C;

      Ids   : Process_Ids := [others => 0];
      Read  : aliased constant String := "r" & ASCII.NUL;
      Write : aliased constant String := "w" & ASCII.NUL;

      --  Reopen Stream on NUL. A failure leaves a stream that fails on use,
      --  as it would have anyway, so the result is not acted on.
      procedure Reopen_On_Null (Mode : String; Stream : Interfaces.C_Streams.FILEs) is
         Null_Device : aliased constant String := "NUL" & ASCII.NUL;
         Reopened    : constant Interfaces.C_Streams.FILEs :=
           Interfaces.C_Streams.freopen (Null_Device'Address, Mode'Address, Stream);
         pragma Unreferenced (Reopened);
      begin
         null;
      end Reopen_On_Null;
   begin
      --  Room for two: one is this process, a second means the console is
      --  shared (a shell is on it too) and is kept.
      if Get_Console_Process_List (Ids'Address, Ids'Length) /= 1 then
         return;
      end if;
      if Free_Console = 0 then
         return;
      end if;
      --  The C streams Ada.Text_IO goes through still hold the console's
      --  handles, which are gone; reopened on NUL they stay the same streams,
      --  so Text_IO's Standard_Output and Standard_Error keep working.
      Reopen_On_Null (Read, Interfaces.C_Streams.stdin);
      Reopen_On_Null (Write, Interfaces.C_Streams.stdout);
      Reopen_On_Null (Write, Interfaces.C_Streams.stderr);
   end Release_Unshared_Console;

end Hostkit.Console;
