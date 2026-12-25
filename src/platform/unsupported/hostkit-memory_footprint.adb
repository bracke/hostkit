package body Hostkit.Memory_Footprint is

   --  No known way to ask this host, so it cannot tell.
   function Current (Value : out Amount) return Boolean is
   begin
      Value := 0;
      return False;
   end Current;

end Hostkit.Memory_Footprint;
