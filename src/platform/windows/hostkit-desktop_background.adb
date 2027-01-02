with Interfaces.C;
with System;
with Hostkit.Windows_Paths;

package body Hostkit.Desktop_Background is

   use type Interfaces.C.int;

   function System_Parameters_Info
     (Action, Parameter : Interfaces.C.unsigned; Data : System.Address; Flags : Interfaces.C.unsigned)
      return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "SystemParametersInfoW";

   SPI_SETDESKWALLPAPER : constant := 20;
   --  SPIF_UPDATEINIFILE and SPIF_SENDCHANGE: kept, and told to the desktop.
   Keep_And_Tell        : constant := 3;

   function Is_Supported return Boolean is (True);

   function Set (Picture : String) return Boolean is
      Path : constant Wide_String := Hostkit.Windows_Paths.From_UTF_8 (Picture) & Wide_Character'Val (0);
   begin
      return System_Parameters_Info (SPI_SETDESKWALLPAPER, 0, Path'Address, Keep_And_Tell) /= 0;
   end Set;

end Hostkit.Desktop_Background;
