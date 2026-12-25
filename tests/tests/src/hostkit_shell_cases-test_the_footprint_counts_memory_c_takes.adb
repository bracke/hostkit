with Interfaces.C;
with System;

with Hostkit.Memory_Footprint;

separate (Hostkit_Shell_Cases)
procedure Test_The_Footprint_Counts_Memory_C_Takes
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);

   use type System.Address;
   use type Hostkit.Host.Kind;
   use type Hostkit.Memory_Footprint.Amount;

   function C_Malloc (Size : Interfaces.C.size_t) return System.Address
     with Import, Convention => C, External_Name => "malloc";

   function C_Memset (Block : System.Address; Value : Interfaces.C.int; Size : Interfaces.C.size_t)
     return System.Address
     with Import, Convention => C, External_Name => "memset";

   procedure C_Free (Block : System.Address)
     with Import, Convention => C, External_Name => "free";

   MiB   : constant := 1_024 * 1_024;
   Taken : constant := 64 * MiB;

   Known : constant Boolean := Hostkit.Host.Current in Hostkit.Host.Linux | Hostkit.Host.MacOS | Hostkit.Host.Windows;
   Before, After, Final : Hostkit.Memory_Footprint.Amount;
   Block : System.Address;
begin
   Assert (Hostkit.Memory_Footprint.Current (Before) = Known, "only Linux, macOS and Windows can tell");
   if not Known then
      Assert (Before = 0, "a host that cannot tell reads nothing");
      return;
   end if;
   Assert (Before > MiB, "a running process holds more than a MiB:" & Before'Image);

   --  Memory C takes, written so the host really gives it: no counter of
   --  the program's own allocations would see it.
   Block := C_Malloc (Taken);
   Assert (Block /= System.Null_Address, "malloc gave nothing");
   Assert (C_Memset (Block, 1, Taken) = Block, "memset wrote elsewhere");
   Assert (Hostkit.Memory_Footprint.Current (After), "the host could tell before, and not now");
   C_Free (Block);
   Assert (After >= Before + Taken / 2,
           "64 MiB written moved the footprint from" & Before'Image & " to" & After'Image);

   --  Freed and given back, the block no longer counts, except on macOS,
   --  whose allocator on Apple silicon kept it counted in CI.
   Hostkit.Memory_Footprint.Give_Back;
   if Hostkit.Host.Current = Hostkit.Host.MacOS then
      return;
   end if;
   Assert (Hostkit.Memory_Footprint.Current (Final), "the host could tell before, and not now");
   if Final + Taken / 2 > After then
      --  A host may take the pages back a little later: read once more.
      delay 1.0;
      Assert (Hostkit.Memory_Footprint.Current (Final), "the host could tell before, and not now");
   end if;
   Assert (Final + Taken / 2 <= After,
           "64 MiB freed and given back left the footprint at" & Final'Image & " (before taking" & Before'Image
           & ", written" & After'Image & ")");
end Test_The_Footprint_Counts_Memory_C_Takes;
