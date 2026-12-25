with Hostkit.Limits;

package body Hostkit.Memory_Ceiling is

   use type Hostkit.Limits.Amount;

   --  Linux counts RLIMIT_DATA against every private writable mapping since
   --  4.7, not only the heap brk grows, so the data-size limit is the ceiling:
   --  a malloc past it gets ENOMEM from mmap and returns null. Both numbers are
   --  bytes and Unbounded is the same constant, so they pass through as is.

   function Ceiling (Value : out Amount) return Boolean is
      Current : Hostkit.Limits.Amount;
   begin
      if not Hostkit.Limits.Limit (Hostkit.Limits.Data_Size, Hostkit.Limits.Soft, Current) then
         Value := Unbounded;
         return False;
      end if;
      Value := Amount (Current);
      return True;
   end Ceiling;

   function Lower (Bytes : Amount) return Boolean is
      Current : Amount;
   begin
      if not Ceiling (Current) then
         return False;
      elsif Current <= Bytes then
         return True;
      end if;
      return Hostkit.Limits.Set_Limit
          (Hostkit.Limits.Data_Size, Hostkit.Limits.Soft, Hostkit.Limits.Amount (Bytes));
   end Lower;

end Hostkit.Memory_Ceiling;
