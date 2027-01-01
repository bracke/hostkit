separate (Hostkit_Suite)
procedure Test_Empty_Environment (T : in out AUnit.Test_Cases.Test_Case'Class) is
   pragma Unreferenced (T);

   Out_Path  : constant String := Ada.Directories.Compose (Scratch, "empty-env.txt");
   Arguments : Hostkit.String_Vectors.Vector;

   --  How many lines the program wrote: one for each variable it has.
   function Variables (Empty, Group : Boolean) return Natural is
      Outcome : constant Hostkit.Process.Process_Outcome :=
        Hostkit.Process.Run_Captured
          (Program           => Companion ("env_reader"),
           Arguments         => Arguments,
           Stdout_Path       => Out_Path,
           Timeout_Ms        => 10_000,
           Whole_Group       => Group,
           Empty_Environment => Empty);
      File  : Ada.Text_IO.File_Type;
      Count : Natural := 0;
   begin
      Assert (Outcome.Started and then not Outcome.Timed_Out and then Outcome.Exit_Status = 0,
              "the program did not run: exit" & Outcome.Exit_Status'Image);
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Out_Path);
      while not Ada.Text_IO.End_Of_File (File) loop
         Ada.Text_IO.Skip_Line (File);
         Count := Count + 1;
      end loop;
      Ada.Text_IO.Close (File);
      return Count;
   end Variables;
begin
   Arguments.Append (To_Unbounded_String ("--all"));
   Assert (Variables (Empty => False, Group => False) > 0, "a program inherited no environment");
   Assert (Variables (Empty => True, Group => False) = 0, "an environment was not empty");
   Assert (Variables (Empty => True, Group => True) = 0, "a group's program had an environment");
   Assert (not Hostkit.Process.Run_Captured
                 ("env_reader", Arguments, Empty_Environment => True, Timeout_Ms => 10_000).Started
           or else Hostkit.Host.Current = Hostkit.Host.Windows,
           "a program with no path was looked up though there is no PATH");
end Test_Empty_Environment;
