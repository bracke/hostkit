with Interfaces.C;
with System;

package body Hostkit.System_Memory is

   use type Interfaces.C.int;
   use type Interfaces.C.size_t;
   use type Interfaces.Unsigned_32;
   use type Interfaces.Unsigned_64;

   function Sysctl_By_Name
     (Name    : Interfaces.C.char_array;
      Old_P   : System.Address;
      Old_Len : access Interfaces.C.size_t;
      New_P   : System.Address;
      New_Len : Interfaces.C.size_t) return Interfaces.C.int
     with Import, Convention => C, External_Name => "sysctlbyname";

   function Physical (Value : out Amount) return Boolean is
      Read   : aliased Amount := 0;
      Length : aliased Interfaces.C.size_t := Amount'Size / 8;
   begin
      Value := 0;
      if Sysctl_By_Name
           (Interfaces.C.To_C ("hw.memsize"), Read'Address, Length'Access, System.Null_Address, 0) /= 0
        or else Length /= Amount'Size / 8
      then
         return False;
      end if;
      Value := Read;
      return True;
   end Physical;

   --  vm_statistics64 as words of four bytes, 38 of them (HOST_VM_INFO64_COUNT).
   --  Free pages count the speculative ones, which are file-backed too.
   type Statistics is array (0 .. 37) of Interfaces.Unsigned_32 with Convention => C;
   Free_Word        : constant := 0;
   Purgeable_Word   : constant := 22;
   Speculative_Word : constant := 23;
   File_Backed_Word : constant := 34;
   HOST_VM_INFO64   : constant := 4;

   Task_Self : Interfaces.Unsigned_32
     with Import, Volatile, Convention => C, External_Name => "mach_task_self_";

   function Host_Self return Interfaces.Unsigned_32
     with Import, Convention => C, External_Name => "mach_host_self";

   function Port_Deallocate (Owner, Port : Interfaces.Unsigned_32) return Interfaces.C.int
     with Import, Convention => C, External_Name => "mach_port_deallocate";

   function Host_Statistics
     (Host   : Interfaces.Unsigned_32;
      Flavor : Interfaces.C.int;
      Info   : System.Address;
      Count  : access Interfaces.Unsigned_32) return Interfaces.C.int
     with Import, Convention => C, External_Name => "host_statistics64";

   function Host_Page_Size
     (Host : Interfaces.Unsigned_32; Size : access Interfaces.C.size_t) return Interfaces.C.int
     with Import, Convention => C, External_Name => "host_page_size";

   function Available (Value : out Amount) return Boolean is
      Host  : constant Interfaces.Unsigned_32 := Host_Self;
      Read  : aliased Statistics := [others => 0];
      Count : aliased Interfaces.Unsigned_32 := Statistics'Length;
      Page  : aliased Interfaces.C.size_t := 0;
      Good  : constant Boolean :=
        Host_Statistics (Host, HOST_VM_INFO64, Read'Address, Count'Access) = 0
        and then Count > File_Backed_Word
        and then Host_Page_Size (Host, Page'Access) = 0;
      Released : constant Interfaces.C.int := Port_Deallocate (Task_Self, Host) with Unreferenced;
   begin
      Value := 0;
      if not Good then
         return False;
      end if;
      Value := (Amount (Read (Free_Word) - Interfaces.Unsigned_32'Min (Read (Free_Word), Read (Speculative_Word)))
                + Amount (Read (Purgeable_Word)) + Amount (Read (File_Backed_Word)))
        * Amount (Page);
      return True;
   end Available;

end Hostkit.System_Memory;
