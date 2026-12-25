with Interfaces.C;
with System;

package body Hostkit.Memory_Ceiling is

   use type Interfaces.C.int;
   use type Interfaces.Unsigned_32;
   use type Interfaces.Unsigned_64;
   use type System.Address;

   --  Windows has no per-process limits, but a job object carries a
   --  process-memory limit: the committed memory any one process in the job
   --  may hold. Past it VirtualAlloc fails, and so does the HeapAlloc behind
   --  malloc. Since Windows 8 a process already in a job can be put in a
   --  second one inside it, which is the case under a CI runner or a
   --  terminal that tracks its children; on an older Windows the assignment
   --  fails and so does Lower.
   --
   --  The job's handle is kept for the life of the process. Nothing closes
   --  it: the job lives as long as the process does either way, and keeping
   --  the handle is what lets a later Lower move the same limit down.

   subtype DWORD is Interfaces.Unsigned_32;
   --  64 bits wide, as Amount is: the pinned compiler builds only 64-bit
   --  Windows programs, so a byte count always fits.
   subtype SIZE_T is Interfaces.C.size_t;

   --  JOBOBJECT_BASIC_LIMIT_INFORMATION. ULONG_PTR is SIZE_T's width.
   type Basic_Limits is record
      Per_Process_User_Time : Interfaces.Integer_64 := 0;
      Per_Job_User_Time     : Interfaces.Integer_64 := 0;
      Limit_Flags           : DWORD := 0;
      Minimum_Working_Set   : SIZE_T := 0;
      Maximum_Working_Set   : SIZE_T := 0;
      Active_Process_Limit  : DWORD := 0;
      Affinity              : SIZE_T := 0;
      Priority_Class        : DWORD := 0;
      Scheduling_Class      : DWORD := 0;
   end record
     with Convention => C;

   --  IO_COUNTERS: six ULONGLONG counts.
   type IO_Counters is array (1 .. 6) of Interfaces.Unsigned_64
     with Convention => C;

   --  JOBOBJECT_EXTENDED_LIMIT_INFORMATION.
   type Extended_Limits is record
      Basic                : Basic_Limits;
      IO                   : IO_Counters := [others => 0];
      Process_Memory_Limit : SIZE_T := 0;
      Job_Memory_Limit     : SIZE_T := 0;
      Peak_Process_Memory  : SIZE_T := 0;
      Peak_Job_Memory      : SIZE_T := 0;
   end record
     with Convention => C;

   pragma Compile_Time_Error
     (Extended_Limits'Size /= 144 * 8 and then System.Word_Size = 64,
      "JOBOBJECT_EXTENDED_LIMIT_INFORMATION is 144 bytes on 64-bit Windows");

   Extended_Limit_Information : constant Interfaces.C.int := 9;
   Limit_Process_Memory       : constant DWORD := 16#0000_0100#;
   Limit_Job_Memory           : constant DWORD := 16#0000_0200#;
   Limit_Silent_Breakaway_Ok  : constant DWORD := 16#0000_1000#;

   function Create_Job_Object
     (Attributes : System.Address; Name : System.Address) return System.Address
     with Import, Convention => Stdcall, External_Name => "CreateJobObjectW";

   function Set_Information_Job_Object
     (Job : System.Address; Class : Interfaces.C.int; Info : access Extended_Limits; Length : DWORD)
      return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "SetInformationJobObject";

   function Query_Information_Job_Object
     (Job : System.Address; Class : Interfaces.C.int; Info : access Extended_Limits; Length : DWORD;
      Returned : System.Address) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "QueryInformationJobObject";

   function Assign_Process_To_Job_Object (Job, Process : System.Address) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "AssignProcessToJobObject";

   function Is_Process_In_Job
     (Process : System.Address; Job : System.Address; Result : access Interfaces.C.int)
      return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "IsProcessInJob";

   --  A pseudo-handle that always means this process; never closed.
   function Get_Current_Process return System.Address
     with Import, Convention => Stdcall, External_Name => "GetCurrentProcess";

   Info_Length : constant DWORD := Extended_Limits'Size / 8;

   Job      : System.Address := System.Null_Address;
   Assigned : Boolean := False;

   function Ceiling (Value : out Amount) return Boolean is
      In_Job : aliased Interfaces.C.int := 0;
      Info   : aliased Extended_Limits;
   begin
      Value := Unbounded;
      if Is_Process_In_Job (Get_Current_Process, System.Null_Address, In_Job'Access) = 0 then
         return False;
      elsif In_Job = 0 then
         return True;
      end if;

      --  A null handle asks about the job this process is immediately in.
      if Query_Information_Job_Object
          (System.Null_Address, Extended_Limit_Information, Info'Access, Info_Length, System.Null_Address) = 0
      then
         return False;
      end if;

      if (Info.Basic.Limit_Flags and Limit_Process_Memory) /= 0 then
         Value := Amount (Info.Process_Memory_Limit);
      end if;
      if (Info.Basic.Limit_Flags and Limit_Job_Memory) /= 0 then
         Value := Amount'Min (Value, Amount (Info.Job_Memory_Limit));
      end if;
      return True;
   end Ceiling;

   function Lower (Bytes : Amount) return Boolean is
      Current : Amount;
      Info    : aliased Extended_Limits;
   begin
      if not Ceiling (Current) then
         return False;
      elsif Current <= Bytes then
         return True;
      end if;

      if Job = System.Null_Address then
         Job := Create_Job_Object (System.Null_Address, System.Null_Address);
         if Job = System.Null_Address then
            return False;
         end if;
      end if;

      Info.Basic.Limit_Flags := Limit_Process_Memory or Limit_Silent_Breakaway_Ok;
      Info.Process_Memory_Limit := SIZE_T (Bytes);
      if Set_Information_Job_Object (Job, Extended_Limit_Information, Info'Access, Info_Length) = 0 then
         return False;
      end if;

      if not Assigned then
         if Assign_Process_To_Job_Object (Job, Get_Current_Process) = 0 then
            return False;
         end if;
         Assigned := True;
      end if;

      return Ceiling (Current) and then Current <= Bytes;
   end Lower;

end Hostkit.Memory_Ceiling;
