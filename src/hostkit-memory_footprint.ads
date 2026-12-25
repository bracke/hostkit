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

   --  Have the C allocator give the host back what it keeps of freed blocks,
   --  so the footprint shows what is in use: macOS keeps large freed blocks
   --  cached and counted (malloc_zone_pressure_relief), glibc keeps its
   --  heap's top (malloc_trim), the Windows C run-time its heap
   --  (_heapmin). Apple silicon's allocator, in CI, kept a freed 64 MiB
   --  block counted even so. Takes the allocator's locks: not for inside the allocator
   --  while one is held. Nothing where the host has no such call.
   procedure Give_Back;

end Hostkit.Memory_Footprint;
