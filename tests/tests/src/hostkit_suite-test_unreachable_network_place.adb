with Hostkit.Network_Places;
separate (Hostkit_Suite)
procedure Test_Unreachable_Network_Place (T : in out AUnit.Test_Cases.Test_Case'Class) is
   pragma Unreferenced (T);
   use type Hostkit.Network_Places.Connect_Status;
   Folder, Detail : Hostkit.UString;
   Status         : constant Hostkit.Network_Places.Connect_Status :=
     Hostkit.Network_Places.Connect ("no-such-scheme://files.invalid/share", Folder, Detail);
begin
   AUnit.Assertions.Assert (Status /= Hostkit.Network_Places.Connected, "an unknown kind of address is not connected");
   AUnit.Assertions.Assert (Ada.Strings.Unbounded.Length (Folder) = 0, "and gives no folder");
end Test_Unreachable_Network_Place;
