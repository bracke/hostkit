with Interfaces.C_Streams;
with System;

with Hostkit.Win32;

--  Windows: standard streams without a handle -- a GUI-subsystem program run
--  without redirection -- are connected to the parent's console when it has
--  one, or to NUL.
package body Hostkit.Console is

   use type Hostkit.Win32.BOOL;
   use type Hostkit.Win32.HANDLE;

   --  GetStdHandle: the handle behind standard input (-10), output (-11) or
   --  error (-12); null or INVALID_HANDLE_VALUE when there is none.
   function Get_Std_Handle (Which : Hostkit.Win32.DWORD) return Hostkit.Win32.HANDLE
     with Import, Convention => Stdcall, External_Name => "GetStdHandle";

   --  AttachConsole: attach to the console of Process, or of the parent with
   --  ATTACH_PARENT_PROCESS. Nonzero on success; zero when the parent has no
   --  console or this process already has one.
   function Attach_Console (Process : Hostkit.Win32.DWORD) return Hostkit.Win32.BOOL
     with Import, Convention => Stdcall, External_Name => "AttachConsole";

   Std_Input             : constant Hostkit.Win32.DWORD := 16#FFFF_FFF6#;
   Std_Output            : constant Hostkit.Win32.DWORD := 16#FFFF_FFF5#;
   Std_Error             : constant Hostkit.Win32.DWORD := 16#FFFF_FFF4#;
   Attach_Parent_Process : constant Hostkit.Win32.DWORD := 16#FFFF_FFFF#;

   --  Whether the standard handle Which is missing.
   function Missing (Which : Hostkit.Win32.DWORD) return Boolean is
      Handle : constant Hostkit.Win32.HANDLE := Get_Std_Handle (Which);
   begin
      return Handle = System.Null_Address or else Handle = Hostkit.Win32.Invalid_Handle_Value;
   end Missing;

   --  Reopen Stream on the device Name (NUL, CONOUT$). A failure leaves a
   --  stream that fails on use, as it would have anyway, so the result is not
   --  acted on.
   procedure Reopen (Name : String; Mode : String; Stream : Interfaces.C_Streams.FILEs) is
      Device   : aliased constant String := Name & ASCII.NUL;
      Opening  : aliased constant String := Mode & ASCII.NUL;
      Reopened : constant Interfaces.C_Streams.FILEs :=
        Interfaces.C_Streams.freopen (Device'Address, Opening'Address, Stream);
      pragma Unreferenced (Reopened);
   begin
      null;
   end Reopen;

   procedure Attach_To_Parent_Console is
      Input    : constant Boolean := Missing (Std_Input);
      Output   : constant Boolean := Missing (Std_Output);
      Error    : constant Boolean := Missing (Std_Error);
      Attached : Boolean := False;
   begin
      if Output or else Error then
         Attached := Attach_Console (Attach_Parent_Process) /= 0;
      end if;
      --  The C streams Ada.Text_IO goes through are reopened in place, so
      --  Standard_Output and Standard_Error stay the same streams.
      if Input then
         Reopen ("NUL", "r", Interfaces.C_Streams.stdin);
      end if;
      if Output then
         Reopen ((if Attached then "CONOUT$" else "NUL"), "w", Interfaces.C_Streams.stdout);
      end if;
      if Error then
         Reopen ((if Attached then "CONOUT$" else "NUL"), "w", Interfaces.C_Streams.stderr);
      end if;
   end Attach_To_Parent_Console;

end Hostkit.Console;
