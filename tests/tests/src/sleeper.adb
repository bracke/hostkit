with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with GNAT.OS_Lib;
with Hostkit.Spawn;
with Ada.Command_Line;
with Ada.Text_IO;

procedure Sleeper is
   --  Prints a line to each stream, then refuses to finish -- so a timeout has something
   --  real to kill, and the capture has something real to capture.
   procedure Lead is
      use type Hostkit.Spawn.Spawn_Outcome;
      Child : Hostkit.Spawn.Process_Handle;
      File  : Ada.Text_IO.File_Type;
   begin
      if Hostkit.Spawn.Start
        (Ada.Command_Line.Command_Name, [Ada.Strings.Unbounded.To_Unbounded_String ("--child")],
         (others => <>), Child) /= Hostkit.Spawn.Spawn_Ok
      then
         raise Program_Error;
      end if;
      Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Ada.Command_Line.Argument (2));
      Ada.Text_IO.Put (File, Hostkit.Spawn.Process_Id (Child)'Image);
      Ada.Text_IO.Close (File);
      if Ada.Command_Line.Argument (1) = "--wait" then
         delay 60.0;
      end if;
   end Lead;

   procedure Parent_Environment is
      package OS renames GNAT.OS_Lib;
      use type OS.File_Descriptor;
      File   : Ada.Text_IO.File_Type;
      Buffer : String (1 .. 4_096);
      Input  : OS.File_Descriptor;
      Last   : Integer;
   begin
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, "/proc/self/status");
      loop
         declare
            Line : constant String := Ada.Text_IO.Get_Line (File);
         begin
            if Ada.Strings.Fixed.Index (Line, "PPid:") = 1 then
               Input := OS.Open_Read ("/proc/" & Line (7 .. Line'Last) & "/environ", OS.Binary);
               exit;
            end if;
         end;
      end loop;
      Ada.Text_IO.Close (File);
      if Input = OS.Invalid_FD then
         raise Program_Error;
      end if;
      loop
         Last := OS.Read (Input, Buffer'Address, Buffer'Length);
         exit when Last = 0;
         if Last < 0 then
            raise Program_Error;
         end if;
         for C of Buffer (1 .. Last) loop
            if C = ASCII.NUL then
               Ada.Text_IO.New_Line;
            else
               Ada.Text_IO.Put (C);
            end if;
         end loop;
      end loop;
      OS.Close (Input);
   end Parent_Environment;
begin
   if Ada.Command_Line.Argument_Count = 2 then
      Lead;
      return;
   elsif Ada.Command_Line.Argument_Count = 1 then
      if Ada.Command_Line.Argument (1) = "--child" then
         delay 30.0;
         return;
      elsif Ada.Command_Line.Argument (1) = "--parent-environment" then
         Parent_Environment;
         return;
      end if;
   end if;
   Ada.Text_IO.Put_Line ("out-line");
   Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "err-line");
   Ada.Text_IO.Flush;
   Ada.Text_IO.Flush (Ada.Text_IO.Standard_Error);

   if Ada.Command_Line.Argument_Count >= 1
     and then Ada.Command_Line.Argument (1) = "--hang"
   then
      loop
         delay 1.0;
      end loop;
   end if;
end Sleeper;
