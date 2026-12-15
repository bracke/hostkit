separate (Hostkit_Shell_Cases)
procedure Test_A_Shell_Icon_Comes_Back_Or_None
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   use type Ada.Containers.Count_Type;
   use type Interfaces.Unsigned_8;
   Width, Height : Natural;
   Rgba          : Hostkit.Shell_Icons.Byte_Vectors.Vector;
   Shown         : Boolean := False;
begin
   Hostkit.Shell_Icons.Icon_Of
     (Hostkit.Fs.Join (Hostkit.Fs.Temp_Directory, "hostkit-no-such-file-for-an-icon.lnk"), 32, Width, Height, Rgba);
   Assert (Width = 0 and then Height = 0 and then Rgba.Is_Empty, "a file that is not there had an icon");

   if not Hostkit.Shell_Icons.Supported then
      Hostkit.Shell_Icons.Icon_Of ("/bin/sh", 32, Width, Height, Rgba);
      Assert (Width = 0 and then Rgba.Is_Empty, "a host whose shell gives no icons gave one");
      return;
   end if;

   --  A program every such host has: Windows's explorer.exe, macOS's Finder.
   declare
      Windows : constant String :=
        (if Ada.Environment_Variables.Exists ("SystemRoot")
         then Ada.Environment_Variables.Value ("SystemRoot") else "C:\Windows");
      Program : constant String :=
        (if Ada.Environment_Variables.Exists ("SystemRoot") then Windows & "\explorer.exe"
         else "/System/Library/CoreServices/Finder.app");
   begin
      Hostkit.Shell_Icons.Icon_Of (Program, 48, Width, Height, Rgba);
      Assert (Width > 0 and then Height > 0, "the shell gave no icon for " & Program);
   end;
   Assert (Width <= 256 and then Height <= 256, "the icon is larger than the shell's largest");
   Assert (Rgba.Length = Ada.Containers.Count_Type (4 * Width * Height), "the pixels are not 4 bytes each");
   for I in 0 .. Width * Height - 1 loop
      if Rgba.Element (4 * I + 3) > 0 then
         Shown := True;
         exit;
      end if;
   end loop;
   Assert (Shown, "every pixel of the program's icon is transparent");
end Test_A_Shell_Icon_Comes_Back_Or_None;
