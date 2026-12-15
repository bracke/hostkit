separate (Hostkit_Suite)
procedure Test_Network_Paths_Known_Without_Asking
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   Windows : constant Boolean := Hostkit.Host."=" (Hostkit.Host.Current, Hostkit.Host.Windows);
begin
   Assert (Hostkit.Mounts.Is_Network_Path ("\\server\share\folder"), "a UNC path is a share");
   Assert (Hostkit.Mounts.Is_Network_Path ("//server/share"), "a UNC path with slashes is a share");
   Assert (not Hostkit.Mounts.Is_Network_Path (""), "nothing is no share");
   Assert (not Hostkit.Mounts.Is_Network_Path ("/home/user"), "a local folder is no share");
   Assert (Hostkit.Mounts.Network_Share ("/home/user") = "", "a local folder is mapped to no share");
   if Windows then
      Assert (Hostkit.Mounts.Is_Network_Path ("\\?\UNC\server\share"), "the long UNC form is a share");
      Assert (not Hostkit.Mounts.Is_Network_Path ("\\?\C:\Windows"), "a long local path is no share");
      Assert
        (not Hostkit.Mounts.Is_Network_Path (Hostkit.Environment.Value ("SystemDrive", "C:") & "\"),
         "the system drive is no share");
      Assert
        (Hostkit.Mounts.Network_Share (Hostkit.Environment.Value ("SystemDrive", "C:") & "\") = "",
         "the system drive is mapped to no share");
   else
      Assert (not Hostkit.Mounts.Is_Network_Path ("C:\Users"), "a drive letter is no share off Windows");
      Assert (Hostkit.Mounts.Network_Share ("C:\Users") = "", "no drive letter is mapped to a share off Windows");
   end if;
end Test_Network_Paths_Known_Without_Asking;
