with Interfaces.C;
with System;

package body Hostkit.Memory_Footprint is

   use type Interfaces.C.int;

   --  PROCESS_MEMORY_COUNTERS_EX as words of eight bytes: cb and
   --  PageFaultCount share the first, eight SIZE_T follow, then PrivateUsage.
   type Counters is array (0 .. 9) of Interfaces.Unsigned_64 with Convention => C;
   Private_Word : constant := 9;
   Counters_Size : constant := 80;

   function Current_Process return System.Address
     with Import, Convention => C, External_Name => "GetCurrentProcess";

   function Memory_Info
     (Process : System.Address; Info : System.Address; Size : Interfaces.Unsigned_32) return Interfaces.C.int
     with Import, Convention => C, External_Name => "K32GetProcessMemoryInfo";

   function Current (Value : out Amount) return Boolean is
      Info : aliased Counters := [0 => Counters_Size, others => 0];
   begin
      Value := 0;
      if Memory_Info (Current_Process, Info'Address, Counters_Size) = 0 then
         return False;
      end if;
      Value := Info (Private_Word);
      return True;
   end Current;

   function Heap_Min return Interfaces.C.int
     with Import, Convention => C, External_Name => "_heapmin";

   procedure Give_Back is
      Shrunk : constant Interfaces.C.int := Heap_Min with Unreferenced;
   begin
      null;
   end Give_Back;

end Hostkit.Memory_Footprint;
