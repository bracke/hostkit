package body Hostkit.Memory_Ceiling is

   --  macOS has no job objects, and it will not lower the data-size limit:
   --  setrlimit refuses it, on Intel and Apple silicon alike, which the ceiling
   --  companion in the tests shows. With nothing to set, this refuses.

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
