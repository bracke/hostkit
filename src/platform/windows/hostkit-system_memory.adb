with Interfaces.C;
with System;

package body Hostkit.System_Memory is

   use type Interfaces.C.int;

   --  MEMORYSTATUSEX as words of eight bytes: dwLength and dwMemoryLoad share
   --  the first, then ullTotalPhys, ullAvailPhys and five more.
   type Status is array (0 .. 7) of Interfaces.Unsigned_64 with Convention => C;
   Physical_Word  : constant := 1;
   Available_Word : constant := 2;
   Status_Size    : constant := 64;

   function Memory_Status (Buffer : System.Address) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "GlobalMemoryStatusEx";

   function Word (Index : Natural; Value : out Amount) return Boolean is
      Read : aliased Status := [0 => Status_Size, others => 0];
   begin
      Value := 0;
      if Memory_Status (Read'Address) = 0 then
         return False;
      end if;
      Value := Read (Index);
      return True;
   end Word;

   function Physical (Value : out Amount) return Boolean is (Word (Physical_Word, Value));

   function Available (Value : out Amount) return Boolean is (Word (Available_Word, Value));

end Hostkit.System_Memory;
