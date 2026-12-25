with Interfaces.C;
with System.Storage_Elements;

with Hostkit.Allocations;

separate (Hostkit_Shell_Cases)
procedure Test_A_Block_Holds_What_Was_Asked_For
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);

   use type System.Address;
   use type System.Storage_Elements.Storage_Count;

   function C_Malloc (Size : Interfaces.C.size_t) return System.Address
     with Import, Convention => C, External_Name => "malloc";

   function C_Realloc (Block : System.Address; Size : Interfaces.C.size_t) return System.Address
     with Import, Convention => C, External_Name => "realloc";

   procedure C_Free (Block : System.Address)
     with Import, Convention => C, External_Name => "free";

   Sizes : constant array (1 .. 5) of Positive := [1, 24, 1_000, 100_000, 8 * 1_024 * 1_024];

   Block : System.Address;
begin
   Assert (Hostkit.Allocations.Usable_Size (System.Null_Address) = 0, "a null block holds nothing");

   for Asked of Sizes loop
      Block := C_Malloc (Interfaces.C.size_t (Asked));
      Assert (Block /= System.Null_Address, "malloc gave nothing for" & Asked'Image);
      Assert (Hostkit.Allocations.Usable_Size (Block) >= System.Storage_Elements.Storage_Count (Asked),
              "a block of" & Asked'Image & " holds" & Hostkit.Allocations.Usable_Size (Block)'Image);

      --  Not a constant that was returned whatever the block: one grown
      --  past a page holds at least the new size.
      Block := C_Realloc (Block, Interfaces.C.size_t (Asked + 70_000));
      Assert (Hostkit.Allocations.Usable_Size (Block) >= System.Storage_Elements.Storage_Count (Asked + 70_000),
              "a block grown to" & Integer'Image (Asked + 70_000) & " holds"
              & Hostkit.Allocations.Usable_Size (Block)'Image);
      C_Free (Block);
   end loop;
end Test_A_Block_Holds_What_Was_Asked_For;
