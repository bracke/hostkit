with Interfaces.C;

package body Hostkit.Allocations is

   use type System.Address;

   function C_Size (Block : System.Address) return Interfaces.C.size_t
     with Import, Convention => C, External_Name => "malloc_usable_size";

   function Usable_Size
     (Block : System.Address) return System.Storage_Elements.Storage_Count is
   begin
      if Block = System.Null_Address then
         return 0;
      end if;
      return System.Storage_Elements.Storage_Count (C_Size (Block));
   end Usable_Size;

end Hostkit.Allocations;
