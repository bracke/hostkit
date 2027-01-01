with Ada.Strings.Fixed;
with Interfaces.C;
with System;

package body Hostkit.System_Memory is

   use type Interfaces.C.int;
   use type Interfaces.C.ptrdiff_t;
   use type Interfaces.Unsigned_64;

   function C_Open (Path : System.Address; Flags : Interfaces.C.int) return Interfaces.C.int
     with Import, Convention => C, External_Name => "open";
   function C_Read
     (File : Interfaces.C.int; Buffer : System.Address; Count : Interfaces.C.size_t) return Interfaces.C.ptrdiff_t
     with Import, Convention => C, External_Name => "read";
   function C_Close (File : Interfaces.C.int) return Interfaces.C.int
     with Import, Convention => C, External_Name => "close";

   O_RDONLY_CLOEXEC : constant := 8#2000000#;

   Meminfo : aliased constant String := "/proc/meminfo" & ASCII.NUL;

   --  One line of /proc/meminfo, "Name:   1234 kB", in bytes. The lines asked
   --  for are among the first three, and the kernel hands the file out in one
   --  read.
   function Line (Name : String; Value : out Amount) return Boolean is
      Buffer : aliased String (1 .. 4_096);
      File   : constant Interfaces.C.int := C_Open (Meminfo'Address, O_RDONLY_CLOEXEC);
      Got    : Interfaces.C.ptrdiff_t;
      Start  : Natural;
      Count  : Amount := 0;
      Digits_Seen : Boolean := False;
   begin
      Value := 0;
      if File < 0 then
         return False;
      end if;
      Got := C_Read (File, Buffer'Address, Buffer'Length);
      if C_Close (File) /= 0 or else Got <= 0 then
         return False;
      end if;
      Start := Ada.Strings.Fixed.Index (Buffer (1 .. Natural (Got)), Name);
      if Start = 0 then
         return False;
      end if;
      for C of Buffer (Start + Name'Length .. Natural (Got)) loop
         if C in '0' .. '9' then
            if Count > (Amount'Last / 1_024 - 9) / 10 then
               return False;
            end if;
            Count := Count * 10 + Character'Pos (C) - Character'Pos ('0');
            Digits_Seen := True;
         else
            exit when Digits_Seen or else C /= ' ';
         end if;
      end loop;
      Value := Count * 1_024;
      return Digits_Seen;
   end Line;

   function Physical (Value : out Amount) return Boolean is (Line ("MemTotal:", Value));

   function Available (Value : out Amount) return Boolean is (Line ("MemAvailable:", Value));

end Hostkit.System_Memory;
