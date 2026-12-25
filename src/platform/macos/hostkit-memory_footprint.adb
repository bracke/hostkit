with Interfaces.C;
with System;

package body Hostkit.Memory_Footprint is

   use type Interfaces.C.int;
   use type Interfaces.Unsigned_32;

   --  task_vm_info as words of eight bytes: phys_footprint sits at byte 144,
   --  after eighteen of them (the two 32-bit counts share one), and was added
   --  in the structure's first revision, 38 natural_t long.
   type Info_Words is array (0 .. 63) of Interfaces.Unsigned_64 with Convention => C;
   Footprint_Word : constant := 18;
   Revision_1_Count : constant := 38;
   TASK_VM_INFO : constant := 22;

   Task_Self : Interfaces.Unsigned_32
     with Import, Volatile, Convention => C, External_Name => "mach_task_self_";

   function Task_Info
     (Target : Interfaces.Unsigned_32;
      Flavor : Interfaces.C.int;
      Info   : System.Address;
      Count  : access Interfaces.Unsigned_32) return Interfaces.C.int
     with Import, Convention => C, External_Name => "task_info";

   function Current (Value : out Amount) return Boolean is
      Info  : aliased Info_Words := [others => 0];
      Count : aliased Interfaces.Unsigned_32 := Info_Words'Size / 32;
   begin
      Value := 0;
      if Task_Info (Task_Self, TASK_VM_INFO, Info'Address, Count'Access) /= 0
        or else Count < Revision_1_Count
      then
         return False;
      end if;
      Value := Info (Footprint_Word);
      return True;
   end Current;

   function Pressure_Relief (Zone : System.Address; Goal : Interfaces.C.size_t) return Interfaces.C.size_t
     with Import, Convention => C, External_Name => "malloc_zone_pressure_relief";

   procedure Give_Back is
      Relieved : constant Interfaces.C.size_t := Pressure_Relief (System.Null_Address, 0) with Unreferenced;
   begin
      null;
   end Give_Back;

end Hostkit.Memory_Footprint;
