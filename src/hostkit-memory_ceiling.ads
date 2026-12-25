with Interfaces;

--  A ceiling on the memory this process may take, enforced by the host.
--
--  Hostkit.Limits answers the POSIX question, and on Linux the data-size limit
--  is this ceiling: since Linux 4.7 it counts every private writable mapping,
--  which is where malloc puts large blocks. The other hosts answer differently,
--  and that difference is why this is its own package. Windows has no
--  per-process limits but has job objects, and a job's process-memory limit
--  is the same ceiling counted as committed memory. macOS has neither: it
--  will not lower the data-size limit (setrlimit refused it on Intel and
--  Apple silicon alike), so there is no ceiling to set -- and this says so.
--
--  What the ceiling counts is everything the process allocates, whichever
--  library or driver asked: a program that counts its own allocations still
--  needs this for the memory its C libraries take.
package Hostkit.Memory_Ceiling is

   --  Bytes.
   subtype Amount is Interfaces.Unsigned_64;

   --  No ceiling at all.
   Unbounded : constant Amount := Amount'Last;

   --  Make the host refuse this process memory past Bytes, from now on.
   --
   --  Only ever lowers: a ceiling already at or below Bytes, as a user or a
   --  parent set it, stays, and the answer is True. Past the ceiling an
   --  allocation fails the way it would with the memory gone -- malloc returns
   --  null and an Ada allocator raises Storage_Error.
   --
   --  Linux: the soft data-size limit, which children inherit. Windows: a job
   --  object with a process-memory limit, nested inside any job the process is
   --  already in; processes this one starts break away from it silently, so a
   --  browser opened for a link does not get this program's ceiling. macOS
   --  and any other host: False, since there is nothing there to set.
   --
   --  Not task-safe: call it once, before starting tasks.
   --
   --  @param Bytes The ceiling.
   --  @return Whether the host now enforces a ceiling no higher than Bytes.
   function Lower (Bytes : Amount) return Boolean;

   --  The ceiling the host enforces on this process now.
   --
   --  Windows: the limit of the job this process is immediately in; a job
   --  around that one may be lower and is not seen. Unbounded when there is
   --  no ceiling.
   --
   --  @param Value The ceiling, or Unbounded.
   --  @return False where the host enforces none it can say (macOS) or could
   --    not be asked.
   function Ceiling (Value : out Amount) return Boolean;

end Hostkit.Memory_Ceiling;
