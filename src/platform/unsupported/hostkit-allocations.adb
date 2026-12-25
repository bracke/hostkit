package body Hostkit.Allocations is

   --  No known way to ask this host's allocator, so it cannot tell.
   function Usable_Size
     (Block : System.Address) return System.Storage_Elements.Storage_Count
   is
      pragma Unreferenced (Block);
   begin
      return 0;
   end Usable_Size;

end Hostkit.Allocations;
