package body Hostkit.Memory_Ceiling is

   --  No known way to set a memory ceiling on this host.

   function Lower (Bytes : Amount) return Boolean is
      pragma Unreferenced (Bytes);
   begin
      return False;
   end Lower;

   function Ceiling (Value : out Amount) return Boolean is
   begin
      Value := Unbounded;
      return False;
   end Ceiling;

end Hostkit.Memory_Ceiling;
