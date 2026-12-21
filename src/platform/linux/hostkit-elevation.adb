with Ada.Environment_Variables;
with Ada.Strings.Unbounded;

with Hostkit.Process;

--  polkit's pkexec runs a program as root after the desktop's agent asks for
--  the password, and clears the environment: the variables a window needs
--  to reach the user's display are handed on through env.
package body Hostkit.Elevation is

   use Ada.Strings.Unbounded;

   function Available return Boolean is (Hostkit.Process.Locate ("pkexec") /= "");

   function Launch (Program : String; Arguments : String_Vectors.Vector) return Boolean is
      Pkexec : constant String := Hostkit.Process.Locate ("pkexec");
      Passed : String_Vectors.Vector;
   begin
      if Pkexec = "" or else Program = "" then
         return False;
      end if;
      Passed.Append (To_Unbounded_String ("env"));
      for Name of String_Vectors.Vector'
        [To_Unbounded_String ("DISPLAY"), To_Unbounded_String ("WAYLAND_DISPLAY"),
         To_Unbounded_String ("XAUTHORITY"), To_Unbounded_String ("XDG_RUNTIME_DIR"),
         To_Unbounded_String ("XDG_SESSION_TYPE"), To_Unbounded_String ("LANG")]
      loop
         if Ada.Environment_Variables.Exists (To_String (Name)) then
            Passed.Append (Name & "=" & Ada.Environment_Variables.Value (To_String (Name)));
         end if;
      end loop;
      Passed.Append (To_Unbounded_String (Program));
      Passed.Append (Arguments);
      return Hostkit.Process.Launch (Pkexec, Passed);
   end Launch;

end Hostkit.Elevation;
