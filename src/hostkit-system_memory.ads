with Interfaces;

--  The machine's memory, as its host counts it: how much there is, and how
--  much could be handed out now. For a program to size what it loads by the
--  machine it runs on; what the process itself holds is
--  Hostkit.Memory_Footprint's.
package Hostkit.System_Memory is

   subtype Amount is Interfaces.Unsigned_64;

   --  Read the bytes of physical memory the machine has.
   --
   --  Linux reads MemTotal (/proc/meminfo), what the kernel has to manage;
   --  macOS hw.memsize; Windows ullTotalPhys (GlobalMemoryStatusEx).
   --
   --  @param Value The bytes there are; 0 when it cannot tell.
   --  @return False when the host cannot tell.
   function Physical (Value : out Amount) return Boolean;

   --  Read the bytes the host could hand out now without swapping, the
   --  cached files it would give up for them included.
   --
   --  Linux reads MemAvailable, the kernel's own estimate; macOS counts the
   --  free, purgeable and file-backed pages (host_statistics64); Windows
   --  reads ullAvailPhys, which takes in its standby list. A moment's answer:
   --  another program may take the memory next.
   --
   --  @param Value The bytes available; 0 when it cannot tell.
   --  @return False when the host cannot tell.
   function Available (Value : out Amount) return Boolean;

end Hostkit.System_Memory;
