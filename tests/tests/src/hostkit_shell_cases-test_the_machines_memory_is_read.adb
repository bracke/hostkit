with Hostkit.Memory_Footprint;
with Hostkit.System_Memory;

separate (Hostkit_Shell_Cases)
procedure Test_The_Machines_Memory_Is_Read
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);

   use type Hostkit.Host.Kind;
   use type Hostkit.System_Memory.Amount;

   MiB   : constant := 1_024 * 1_024;
   Known : constant Boolean := Hostkit.Host.Current in Hostkit.Host.Linux | Hostkit.Host.MacOS | Hostkit.Host.Windows;
   There, Again, Free, Held : Hostkit.System_Memory.Amount;
begin
   Assert (Hostkit.System_Memory.Physical (There) = Known, "only Linux, macOS and Windows can tell");
   Assert (Hostkit.System_Memory.Available (Free) = Known, "the host tells how much there is, and not what is free");
   if not Known then
      Assert (There = 0 and then Free = 0, "a host that cannot tell reads nothing");
      return;
   end if;
   Assert (There in 256 * MiB .. 2**50, "no machine this runs on has so much memory:" & There'Image);
   Assert (Free in MiB .. There, "of" & There'Image & " bytes," & Free'Image & " are available");
   Assert (Hostkit.System_Memory.Physical (Again), "the machine told its memory before, and not now");
   Assert (Again = There, "the machine's memory changed in a moment");
   Assert (Hostkit.Memory_Footprint.Current (Held), "the process's own memory was not read");
   Assert (Held < There, "the process holds more than there is");
end Test_The_Machines_Memory_Is_Read;
