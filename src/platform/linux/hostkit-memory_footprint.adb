with Interfaces.C;
with System;

package body Hostkit.Memory_Footprint is

   use type Interfaces.C.int;
   use type Interfaces.C.long;
   use type Interfaces.C.ptrdiff_t;
   use type Interfaces.Unsigned_64;

   function C_Open (Path : System.Address; Flags : Interfaces.C.int) return Interfaces.C.int
     with Import, Convention => C, External_Name => "open";
   function C_Read
     (File : Interfaces.C.int; Buffer : System.Address; Count : Interfaces.C.size_t) return Interfaces.C.ptrdiff_t
     with Import, Convention => C, External_Name => "read";
   function C_Close (File : Interfaces.C.int) return Interfaces.C.int
     with Import, Convention => C, External_Name => "close";
   function C_Sysconf (Name : Interfaces.C.int) return Interfaces.C.long
     with Import, Convention => C, External_Name => "sysconf";

   O_RDONLY_CLOEXEC : constant := 8#2000000#;
   SC_PAGESIZE      : constant := 30;

   Statm : aliased constant String := "/proc/self/statm" & ASCII.NUL;

   --  statm is "size resident shared text lib data dt", in pages.
   function Current (Value : out Amount) return Boolean is
      Buffer : aliased String (1 .. 160);
      File   : constant Interfaces.C.int := C_Open (Statm'Address, O_RDONLY_CLOEXEC);
      Got    : Interfaces.C.ptrdiff_t;
      Page   : constant Interfaces.C.long := C_Sysconf (SC_PAGESIZE);
      Pages  : Amount := 0;
      Field  : Natural := 1;
      Digits_Seen : Boolean := False;
   begin
      Value := 0;
      if File < 0 then
         return False;
      end if;
      Got := C_Read (File, Buffer'Address, Buffer'Length);
      if C_Close (File) /= 0 or else Got <= 0 or else Page <= 0 then
         return False;
      end if;
      for C of Buffer (1 .. Natural (Got)) loop
         if C = ' ' then
            exit when Field = 2;
            Field := Field + 1;
         elsif Field = 2 and then C in '0' .. '9' then
            if Pages > (Amount'Last - 9) / 10 then
               return False;
            end if;
            Pages := Pages * 10 + Character'Pos (C) - Character'Pos ('0');
            Digits_Seen := True;
         end if;
      end loop;
      if not Digits_Seen or else Pages > Amount'Last / Amount (Page) then
         return False;
      end if;
      Value := Pages * Amount (Page);
      return True;
   end Current;

   function C_Trim (Pad : Interfaces.C.size_t) return Interfaces.C.int
     with Import, Convention => C, External_Name => "malloc_trim";

   procedure Give_Back is
      Trimmed : constant Interfaces.C.int := C_Trim (0) with Unreferenced;
   begin
      null;
   end Give_Back;

end Hostkit.Memory_Footprint;
