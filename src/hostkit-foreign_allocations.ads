with Interfaces.C;

--  A say over the memory C code allocates: the host's allocator asks the
--  program before each allocation, and fails it as out of memory when told
--  no. For a program to keep its C libraries within a bound where the host
--  will not hold the process to one (Hostkit.Memory_Ceiling).
--
--  macOS: every malloc zone registered when Install is first called has its
--  allocating functions wrapped (malloc, calloc, valloc, realloc growing a
--  block, memalign, and the options and typed variants of zone versions 15
--  and 16); frees are left as they are. Zones created later are not wrapped. Around a fork each zone
--  gets its own functions back, and only the parent is wrapped again.
--  Install then checks that malloc of a large block really comes to the
--  wrappers (wrapping the default zone too when those alone are not
--  reached, as on Intel; small blocks there take a fast path past the zone
--  tables and are not asked), and when not puts the zones back and is
--  False, with Refusal saying so. Other hosts offer no such hook: Install
--  is False there too.
package Hostkit.Foreign_Allocations is

   --  Whether Bytes more may be allocated. Called from inside the
   --  allocator, on any thread, the program's own included: it must not
   --  allocate, block or raise.
   type Admit_Function is access function (Bytes : Interfaces.C.size_t) return Boolean
     with Convention => C;

   --  Have every allocation ask Admit first from now on; null admits all.
   --  Called again, it changes the function and wraps nothing twice.
   --
   --  @param Admit The function asked, or null.
   --  @return False where the host offers no hook, none could be put in, or
   --  the allocator does not come to it.
   function Install (Admit : Admit_Function) return Boolean;

   --  Why the last Install was False, in words for a log; empty when it was
   --  True or none was called.
   function Refusal return String;

   --  What this thread allocates from Begin_Unasked to End_Unasked is not
   --  asked: for a program's own allocations, which it checks before they
   --  reach the allocator. Kept per thread without the language's
   --  thread-local storage, whose first use on a thread allocates on macOS,
   --  so an Admit_Function that used it would come back into itself.
   --  Nothing to do where Install offers no hook.
   procedure Begin_Unasked;
   procedure End_Unasked;

end Hostkit.Foreign_Allocations;
