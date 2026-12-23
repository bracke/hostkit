with Ada.Command_Line;
with Ada.Directories;
with Ada.Strings.Unbounded;

with Hostkit;
with Hostkit.Fs;
with Hostkit.Process;

--  Removes its own file, then starts itself again through
--  Hostkit.Fs.Own_Program and ends with what that copy ended with.
--
--  A companion, because the suite cannot remove its own program. Run it from
--  a copy: status 0 says the second run took place, 3 that it did not.
procedure Restarter is
   Arguments : Hostkit.String_Vectors.Vector;
   Status    : Integer := -1;
begin
   if Ada.Command_Line.Argument_Count >= 1 then
      return;
   end if;
   Ada.Directories.Delete_File (Hostkit.Fs.Own_Executable);
   Arguments.Append (Ada.Strings.Unbounded.To_Unbounded_String ("again"));
   if not Hostkit.Process.Run (Hostkit.Fs.Own_Program, Arguments, Status) then
      Ada.Command_Line.Set_Exit_Status (3);
   end if;
end Restarter;
