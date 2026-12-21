with Hostkit.Elevation;
with Hostkit.Host;
with Hostkit.Process;
separate (Hostkit_Suite)
procedure Test_Elevation_Refuses_Nothing (T : in out AUnit.Test_Cases.Test_Case'Class) is
   pragma Unreferenced (T);
   Nothing : Hostkit.String_Vectors.Vector;
begin
   case Hostkit.Host.Current is
      when Hostkit.Host.Windows =>
         AUnit.Assertions.Assert (Hostkit.Elevation.Available, "Windows asks with User Account Control");
      when Hostkit.Host.Linux =>
         AUnit.Assertions.Assert
           (Hostkit.Elevation.Available = (Hostkit.Process.Locate ("pkexec") /= ""),
            "Linux asks through pkexec, where it is installed");
      when others =>
         AUnit.Assertions.Assert (not Hostkit.Elevation.Available, "elsewhere it cannot ask");
   end case;
   AUnit.Assertions.Assert (not Hostkit.Elevation.Launch ("", Nothing), "no program is never launched");
end Test_Elevation_Refuses_Nothing;
