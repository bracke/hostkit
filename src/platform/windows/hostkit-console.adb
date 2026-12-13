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

   --  GetStdHandle: the handle behind standard input (-10), output (-11) or
   --  error (-12), which may be the console, a file or a pipe.
   function Get_Std_Handle (Which : Hostkit.Win32.DWORD) return Hostkit.Win32.HANDLE
     with Import, Convention => Stdcall, External_Name => "GetStdHandle";

   --  GetConsoleMode: nonzero only when Handle is a console handle, which is
   --  all it is asked here.
   function Get_Console_Mode (Handle : Hostkit.Win32.HANDLE; Mode : System.Address) return Hostkit.Win32.BOOL
     with Import, Convention => Stdcall, External_Name => "GetConsoleMode";

   Std_Input  : constant Hostkit.Win32.DWORD := 16#FFFF_FFF6#;
   Std_Output : constant Hostkit.Win32.DWORD := 16#FFFF_FFF5#;
   Std_Error  : constant Hostkit.Win32.DWORD := 16#FFFF_FFF4#;

   --  Whether the standard handle Which is the console.
   function On_Console (Which : Hostkit.Win32.DWORD) return Boolean is
      Mode : Hostkit.Win32.DWORD := 0;
   begin
      return Get_Console_Mode (Get_Std_Handle (Which), Mode'Address) /= 0;
   end On_Console;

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
      declare
         --  Only the streams that are the console lose their handle; one
         --  redirected to a file or a pipe -- a helper process reporting to
         --  its parent -- is left as it is.
         Input  : constant Boolean := On_Console (Std_Input);
         Output : constant Boolean := On_Console (Std_Output);
         Error  : constant Boolean := On_Console (Std_Error);
      begin
         if Free_Console = 0 then
            return;
         end if;
         --  The C streams Ada.Text_IO goes through still hold the console's
         --  handles, which are gone; reopened on NUL they stay the same
         --  streams, so Text_IO's Standard_Output and Standard_Error keep
         --  working.
         if Input then
            Reopen_On_Null (Read, Interfaces.C_Streams.stdin);
         end if;
         if Output then
            Reopen_On_Null (Write, Interfaces.C_Streams.stdout);
         end if;
         if Error then
            Reopen_On_Null (Write, Interfaces.C_Streams.stderr);
         end if;
      end;
   end Release_Unshared_Console;

end Hostkit.Console;
