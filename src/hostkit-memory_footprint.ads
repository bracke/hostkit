with Interfaces;

--  The memory the process holds now, as its host counts it: every library's
--  allocations together, C libraries and drivers included, which no counter of
--  the program's own allocations sees. For a program to keep itself within a
--  bound where the host will not hold it to one (Hostkit.Memory_Ceiling).
--
--  Linux counts resident memory (/proc/self/statm); macOS the physical
--  footprint the system's memory pressure judges a process by, which on Apple
--  silicon takes in GPU memory too (TASK_VM_INFO); Windows the private bytes
--  committed (GetProcessMemoryInfo). Other hosts cannot tell.
--
--  Allocates nothing, so a program's own allocator can call it.
package Hostkit.Memory_Footprint is

   subtype Amount is Interfaces.Unsigned_64;

   --  Read the bytes the process holds now.
   --
   --  @param Value The bytes held; 0 when it cannot tell.
   --  @return False when the host cannot tell.
   function Current (Value : out Amount) return Boolean;

end Hostkit.Memory_Footprint;
