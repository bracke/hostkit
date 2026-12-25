with Interfaces.C;
with System;

with Hostkit.Foreign_Allocations;

separate (Hostkit_Shell_Cases)
procedure Test_Foreign_Allocations_Ask_First
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);

   use type System.Address;
   use type Interfaces.C.int;
   use type Interfaces.C.size_t;
   use type Hostkit.Host.Kind;

   subtype Size_T is Interfaces.C.size_t;

   function C_Malloc (Size : Size_T) return System.Address
     with Import, Convention => C, External_Name => "malloc";
   function C_Calloc (Count, Size : Size_T) return System.Address
     with Import, Convention => C, External_Name => "calloc";
   function C_Realloc (Block : System.Address; Size : Size_T) return System.Address
     with Import, Convention => C, External_Name => "realloc";
   procedure C_Free (Block : System.Address)
     with Import, Convention => C, External_Name => "free";

   MiB   : constant := 1_024 * 1_024;
   Bound : constant := 100 * MiB;

   function Under_Bound (Bytes : Size_T) return Boolean with Convention => C;
   function Under_Bound (Bytes : Size_T) return Boolean is (Bytes <= Bound);

   Hooked : constant Boolean := Hostkit.Host.Current = Hostkit.Host.MacOS;
   Block, Grown : System.Address;
begin
   Assert (Hostkit.Foreign_Allocations.Install (Under_Bound'Unrestricted_Access) = Hooked,
           "only macOS lets a program ask first");
   if not Hooked then
      return;
   end if;
   begin
      Block := C_Malloc (200 * MiB);
      Assert (Block = System.Null_Address, "malloc past the bound is refused");
      Block := C_Calloc (200, MiB);
      Assert (Block = System.Null_Address, "calloc past the bound is refused");

      Block := C_Malloc (MiB);
      Assert (Block /= System.Null_Address, "malloc within it is given");
      Grown := C_Realloc (Block, 200 * MiB);
      Assert (Grown = System.Null_Address, "realloc growing past it is refused");
      Grown := C_Realloc (Block, 2 * MiB);
      Assert (Grown /= System.Null_Address, "the block is kept, and grows within it");
      C_Free (Grown);
   exception
      when others =>
         Assert (Hostkit.Foreign_Allocations.Install (null), "letting everything through again");
         raise;
   end;

   Assert (Hostkit.Foreign_Allocations.Install (null), "installed again, it changes the function");
   Block := C_Malloc (200 * MiB);
   Assert (Block /= System.Null_Address, "with no function every allocation is given");
   C_Free (Block);
end Test_Foreign_Allocations_Ask_First;
