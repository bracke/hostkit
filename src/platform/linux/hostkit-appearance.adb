with Ada.Environment_Variables;
with Ada.Strings.Unbounded;
with Ada.Text_IO;

with Hostkit.Fs;
with Hostkit.Process;

package body Hostkit.Appearance is

   --  What gsettings prints for the color-scheme key, as a Scheme.
   function Read_Scheme (Line : String) return Scheme is
     (if Line = "'prefer-dark'" then Dark
      elsif Line = "'prefer-light'" then Light
      elsif Line = "'default'" then No_Preference
      else Unknown);

   --  The first line gsettings prints for a key of
   --  org.gnome.desktop.interface, or "" without gsettings or an answer.
   function Interface_Key (Key : String) return String is
      Program : constant String := Hostkit.Process.Locate ("gsettings");
   begin
      if Program = "" then
         return "";
      end if;
      declare
         Folder : constant String := Hostkit.Fs.Create_Temporary_Directory ("hostkit-appearance");
         Output : constant String := Folder & "/value";
         Words  : String_Vectors.Vector;
         Result : Ada.Strings.Unbounded.Unbounded_String;
      begin
         if Folder = "" then
            return "";
         end if;
         Words.Append (Ada.Strings.Unbounded.To_Unbounded_String ("get"));
         Words.Append (Ada.Strings.Unbounded.To_Unbounded_String ("org.gnome.desktop.interface"));
         Words.Append (Ada.Strings.Unbounded.To_Unbounded_String (Key));
         declare
            Outcome : constant Hostkit.Process.Process_Outcome :=
              Hostkit.Process.Run_Captured
                (Program, Words, Stdout_Path => Output, Stderr_Path => Folder & "/errors", Timeout_Ms => 2_000);
            File    : Ada.Text_IO.File_Type;
         begin
            if Outcome.Started and then not Outcome.Timed_Out and then Outcome.Exit_Status = 0 then
               Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Output);
               if not Ada.Text_IO.End_Of_File (File) then
                  Result := Ada.Strings.Unbounded.To_Unbounded_String (Ada.Text_IO.Get_Line (File));
               end if;
               Ada.Text_IO.Close (File);
            end if;
         exception
            when others =>
               if Ada.Text_IO.Is_Open (File) then
                  Ada.Text_IO.Close (File);
               end if;
               Result := Ada.Strings.Unbounded.Null_Unbounded_String;
         end;
         declare
            Removed : constant Hostkit.Fs.Delete_Tree_Outcome := Hostkit.Fs.Delete_Tree_No_Follow (Folder)
              with Unreferenced;
         begin
            return Ada.Strings.Unbounded.To_String (Result);
         end;
      end;
   end Interface_Key;

   function Preferred return Scheme is
      Theme   : constant String :=
        (if Ada.Environment_Variables.Exists ("GTK_THEME") then Ada.Environment_Variables.Value ("GTK_THEME") else "");
   begin
      if Theme'Length > 5 and then Theme (Theme'Last - 4 .. Theme'Last) = ":dark" then
         return Dark;
      end if;
      return Read_Scheme (Interface_Key ("color-scheme"));
   end Preferred;

   function Reduced_Motion return Boolean is (Interface_Key ("enable-animations") = "false");

end Hostkit.Appearance;
