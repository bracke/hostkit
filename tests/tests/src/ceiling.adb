with Ada.Command_Line;

with Hostkit.Host;
with Hostkit.Limits;
with Hostkit.Memory_Ceiling;

procedure Ceiling is
   --  Lowers this process's memory ceiling to 256 MiB and then asks for more
   --  than that, which is only safe to try in a process of its own: the
   --  ceiling cannot be raised again, and a test suite under it would fail in
   --  places that have nothing to do with memory.
   --
   --  Exits 0 when a 64 MiB block was given and a 512 MiB one refused, 1 when
   --  the large one was given too, 2 when even the small one was refused, 4
   --  when the ceiling reads back higher than it was lowered to, 5 when a
   --  second, higher Lower moved it up or refused, and 3 when Lower refused
   --  on Linux or Windows. Elsewhere a refusal is checked for what it claims,
   --  that a lowered data-size limit would bound nothing: 10 when the host
   --  keeps one and lets the 512 MiB block through all the same, 11 when it
   --  refuses the block, and 12 when the host will not lower the limit.

   use type Hostkit.Host.Kind;
   use type Hostkit.Memory_Ceiling.Amount;

   MiB : constant := 1_024 * 1_024;

   type Block is array (Positive range <>) of Character;
   type Block_Access is access Block;

   --  Whether a block of Bytes is given. Never written to: a ceiling that
   --  counts what was asked for has refused it before any page is touched.
   function Given (Bytes : Positive) return Boolean is
      Held : Block_Access;
   begin
      Held := new Block (1 .. Bytes);
      return Held'Length = Bytes;
   exception
      when Storage_Error =>
         return False;
   end Given;

   Now : Hostkit.Memory_Ceiling.Amount;
begin
   if not Hostkit.Memory_Ceiling.Lower (256 * MiB) then
      if Hostkit.Host.Current = Hostkit.Host.Linux or else Hostkit.Host.Current = Hostkit.Host.Windows then
         Ada.Command_Line.Set_Exit_Status (3);
      elsif not Hostkit.Limits.Set_Limit (Hostkit.Limits.Data_Size, Hostkit.Limits.Soft, 256 * MiB) then
         Ada.Command_Line.Set_Exit_Status (12);
      elsif Given (512 * MiB) then
         Ada.Command_Line.Set_Exit_Status (10);
      else
         Ada.Command_Line.Set_Exit_Status (11);
      end if;
   elsif not Hostkit.Memory_Ceiling.Ceiling (Now) or else Now > 256 * MiB then
      Ada.Command_Line.Set_Exit_Status (4);
   elsif not Hostkit.Memory_Ceiling.Lower (1_024 * MiB)
     or else not Hostkit.Memory_Ceiling.Ceiling (Now) or else Now > 256 * MiB
   then
      Ada.Command_Line.Set_Exit_Status (5);
   elsif not Given (64 * MiB) then
      Ada.Command_Line.Set_Exit_Status (2);
   elsif Given (512 * MiB) then
      Ada.Command_Line.Set_Exit_Status (1);
   else
      Ada.Command_Line.Set_Exit_Status (0);
   end if;
end Ceiling;
