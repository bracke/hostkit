separate (Hostkit_Suite)
procedure Test_Empty_Environment (T : in out AUnit.Test_Cases.Test_Case'Class) is
   pragma Unreferenced (T);

   Out_Path  : constant String := Ada.Directories.Compose (Scratch, "empty-env.txt");
   Arguments : Hostkit.String_Vectors.Vector;

   --  The variables the program says it has. Not the one macOS' own libraries
   --  set in a program as it starts, whatever it was given.
   function Variables (Empty, Group : Boolean) return String is
      Outcome : constant Hostkit.Process.Process_Outcome :=
        Hostkit.Process.Run_Captured
          (Program           => Companion ("env_reader"),
           Arguments         => Arguments,
           Stdout_Path       => Out_Path,
           Timeout_Ms        => 10_000,
           Whole_Group       => Group,
           Empty_Environment => Empty);
      File  : Ada.Text_IO.File_Type;
      Names : Unbounded_String;
   begin
      Assert (Outcome.Started and then not Outcome.Timed_Out and then Outcome.Exit_Status = 0,
              "the program did not run: exit" & Outcome.Exit_Status'Image);
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Out_Path);
      while not Ada.Text_IO.End_Of_File (File) loop
         declare
            Name : constant String := Ada.Text_IO.Get_Line (File);
         begin
            if Hostkit.Host.Current /= Hostkit.Host.MacOS or else Name /= "__CF_USER_TEXT_ENCODING" then
               Append (Names, Name & " ");
            end if;
         end;
      end loop;
      Ada.Text_IO.Close (File);
      return To_String (Names);
   end Variables;
begin
   Arguments.Append (To_Unbounded_String ("--all"));
   Assert (Variables (Empty => False, Group => False) /= "", "a program inherited no environment");
   for Group in Boolean loop
      declare
         Left : constant String := Variables (Empty => True, Group => Group);
      begin
         Assert (Left = "", "the environment was not empty: " & Left);
      end;
   end loop;
   Assert (not Hostkit.Process.Run_Captured
                 ("env_reader", Arguments, Empty_Environment => True, Timeout_Ms => 10_000).Started
           or else Hostkit.Host.Current = Hostkit.Host.Windows,
           "a program with no path was looked up though there is no PATH");
end Test_Empty_Environment;
