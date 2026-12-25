package body Hostkit.Memory_Ceiling is

   --  macOS accepts a data-size limit and keeps it, but XNU checks it nowhere
   --  malloc gets memory from: large blocks come from mach_vm_allocate and the
   --  zones grow the same way, and neither is counted. Lowering it would look
   --  like a ceiling and refuse nothing, so this refuses instead.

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
