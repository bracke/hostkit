package body Hostkit.System_Memory is

   --  No known way to ask this host, so it cannot tell.
   function Physical (Value : out Amount) return Boolean is
   begin
      Value := 0;
      return False;
   end Physical;

   function Available (Value : out Amount) return Boolean is
   begin
      Value := 0;
      return False;
   end Available;

end Hostkit.System_Memory;
