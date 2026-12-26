with Interfaces.C;
with System;

package body Hostkit.Appearance is

   use type Interfaces.C.long;
   use type Interfaces.C.unsigned_long;

   HKEY_CURRENT_USER : constant System.Address := System'To_Address (16#8000_0001#);
   RRF_RT_REG_DWORD  : constant := 16#0000_0018#;

   function Reg_Get_Value
     (Key : System.Address; Subkey, Value : Wide_String; Flags : Interfaces.C.unsigned_long;
      Kind : System.Address; Data : System.Address; Size : access Interfaces.C.unsigned_long)
      return Interfaces.C.long
     with Import, Convention => Stdcall, External_Name => "RegGetValueW";

   function System_Parameters_Info
     (Action, Param : Interfaces.C.unsigned; Value : System.Address; Win_Ini : Interfaces.C.unsigned)
      return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "SystemParametersInfoW";

   function Reduced_Motion return Boolean is
      use type Interfaces.C.int;
      SPI_GETCLIENTAREAANIMATION : constant := 16#1042#;
      Enabled : aliased Interfaces.C.int := 1;
   begin
      return System_Parameters_Info (SPI_GETCLIENTAREAANIMATION, 0, Enabled'Address, 0) /= 0 and then Enabled = 0;
   end Reduced_Motion;

   function Preferred return Scheme is
      Subkey : constant Wide_String :=
        "Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" & Wide_Character'Val (0);
      Name   : constant Wide_String := "AppsUseLightTheme" & Wide_Character'Val (0);
      Data   : aliased Interfaces.C.unsigned_long := 1;
      Size   : aliased Interfaces.C.unsigned_long := 4;
   begin
      if Reg_Get_Value (HKEY_CURRENT_USER, Subkey, Name, RRF_RT_REG_DWORD, System.Null_Address, Data'Address,
                        Size'Access) /= 0
      then
         --  Windows before 10 has no such setting.
         return Unknown;
      end if;
      return (if Data = 0 then Dark else Light);
   end Preferred;

end Hostkit.Appearance;
