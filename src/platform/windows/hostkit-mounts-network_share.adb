with Hostkit.Windows_Paths;
with Interfaces.C;
with System;
separate (Hostkit.Mounts)
--  WNetGetConnectionW reads the local list of connections: it answers for
--  a remembered drive whose server is away (ERROR_CONNECTION_UNAVAIL, with
--  the name filled in) without trying to reach it.
function Network_Share (Path : String) return String is
   use type Interfaces.C.unsigned_long;

   No_Error           : constant Interfaces.C.unsigned_long := 0;
   Connection_Unavail : constant Interfaces.C.unsigned_long := 1201;

   function WNet_Get_Connection
     (Local_Name  : System.Address;
      Remote_Name : System.Address;
      Length      : access Interfaces.C.unsigned_long) return Interfaces.C.unsigned_long
     with Import => True, Convention => Stdcall, External_Name => "WNetGetConnectionW";
begin
   if Path'Length < 2
     or else Path (Path'First) not in 'A' .. 'Z' | 'a' .. 'z'
     or else Path (Path'First + 1) /= ':'
   then
      return "";
   end if;
   declare
      Local  : aliased Wide_String :=
        Wide_Character'Val (Character'Pos (Path (Path'First))) & ":" & Wide_Character'Val (0);
      Remote : aliased Wide_String (1 .. 1024) := [others => Wide_Character'Val (0)];
      Length : aliased Interfaces.C.unsigned_long := Remote'Length;
      Status : constant Interfaces.C.unsigned_long :=
        WNet_Get_Connection (Local'Address, Remote'Address, Length'Access);
      Last   : Natural := 0;
   begin
      if Status /= No_Error and then Status /= Connection_Unavail then
         return "";
      end if;
      while Last < Remote'Last and then Remote (Last + 1) /= Wide_Character'Val (0) loop
         Last := Last + 1;
      end loop;
      return Hostkit.Windows_Paths.To_UTF_8 (Remote (1 .. Last));
   end;
exception
   when others =>
      return "";
end Network_Share;
