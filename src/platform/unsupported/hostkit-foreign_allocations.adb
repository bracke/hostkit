package body Hostkit.Foreign_Allocations is

   --  This host's allocator takes no hook a program can put in.
   function Install (Admit : Admit_Function) return Boolean is
      pragma Unreferenced (Admit);
   begin
      return False;
   end Install;

   function Refusal return String is ("this host offers no hook into its C allocator");

end Hostkit.Foreign_Allocations;
