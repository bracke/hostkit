with Hostkit.Win32;
with Interfaces.C;
separate (Hostkit.Mounts)
--  A UNC path, or a drive letter Windows maps to a share. GetDriveType reads
--  the local mapping only: it answers DRIVE_REMOTE at once for a mapped
--  drive whose server is away. The long \\?\UNC\ form is a share too;
--  \\?\X: and \\.\ are local devices and drives.
function Is_Network_Path (Path : String) return Boolean is
   use type Interfaces.C.unsigned;
   Drive_Remote : constant Interfaces.C.unsigned := 4;

   function Is_Separator (C : Character) return Boolean is (C in '/' | '\');

   function Starts (Prefix : String) return Boolean is
     (Path'Length >= Prefix'Length
      and then (for all I in Prefix'Range =>
                  (if Is_Separator (Prefix (I))
                   then Is_Separator (Path (Path'First + I - Prefix'First))
                   else Path (Path'First + I - Prefix'First) = Prefix (I)
                        or else Path (Path'First + I - Prefix'First) =
                          Character'Val (Character'Pos (Prefix (I)) + 32))));

   Body_From : Natural := Path'First;
begin
   if Starts ("\\?\UNC\") then
      return True;
   elsif Starts ("\\?\") or else Starts ("\\.\") then
      Body_From := Path'First + 4;
   elsif Starts ("\\") then
      return True;
   end if;
   if Path'Last >= Body_From + 1
     and then Path (Body_From) in 'A' .. 'Z' | 'a' .. 'z'
     and then Path (Body_From + 1) = ':'
   then
      declare
         Root : aliased Wide_String :=
           Wide_Character'Val (Character'Pos (Path (Body_From))) & ":\" & Wide_Character'Val (0);
      begin
         return Hostkit.Win32.Get_Drive_Type (Root'Address) = Drive_Remote;
      end;
   end if;
   return False;
end Is_Network_Path;
