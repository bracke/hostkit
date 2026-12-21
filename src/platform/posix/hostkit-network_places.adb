with Ada.Characters.Latin_1;
with Ada.Streams.Stream_IO;
with Ada.Strings.Fixed;
with Ada.Strings.Maps;
with Ada.Strings.Unbounded;

with Hostkit.Fs;
with Hostkit.Process;

package body Hostkit.Network_Places is

   use Ada.Strings.Unbounded;

   function "+" (Text : String) return Unbounded_String renames To_Unbounded_String;

   --  Long enough for someone to type a password into the host's dialog.
   Dialog_Wait_Ms : constant := 10 * 60 * 1000;

   --  The whole of the file at Path, or "".
   function Contents (Path : String) return String is
      use Ada.Streams;
      File   : Stream_IO.File_Type;
      Result : Unbounded_String;
      Buffer : Stream_Element_Array (1 .. 4096);
      Last   : Stream_Element_Offset;
   begin
      Stream_IO.Open (File, Stream_IO.In_File, Path);
      while not Stream_IO.End_Of_File (File) loop
         Stream_IO.Read (File, Buffer, Last);
         for Index in Buffer'First .. Last loop
            Append (Result, Character'Val (Buffer (Index)));
         end loop;
      end loop;
      Stream_IO.Close (File);
      return To_String (Result);
   exception
      when Stream_IO.Name_Error | Stream_IO.Use_Error | Stream_IO.End_Error | Stream_IO.Device_Error =>
         if Stream_IO.Is_Open (File) then
            Stream_IO.Close (File);
         end if;
         return "";
   end Contents;

   --  Run Program with Arguments, its input empty, and keep what it wrote.
   --  False when it did not start or did not end in time.
   function Run
     (Program   : String;
      Arguments : String_Vectors.Vector;
      Output    : out Unbounded_String;
      Errors    : out Unbounded_String;
      Status    : out Integer)
      return Boolean
   is
      Folder  : constant String := Hostkit.Fs.Create_Temporary_Directory ("network-place");
      Out_Path : constant String := Folder & "/out";
      Err_Path : constant String := Folder & "/err";
      Outcome : Hostkit.Process.Process_Outcome;
      Ignored : Boolean;
   begin
      Output := Null_Unbounded_String;
      Errors := Null_Unbounded_String;
      Status := -1;
      if Folder = "" then
         return False;
      end if;
      Outcome :=
        Hostkit.Process.Run_Captured
          (Program, Arguments, Stdin_Path => "/dev/null", Stdout_Path => Out_Path, Stderr_Path => Err_Path,
           Timeout_Ms => Dialog_Wait_Ms);
      Output := To_Unbounded_String (Contents (Out_Path));
      Errors := To_Unbounded_String (Contents (Err_Path));
      Status := Outcome.Exit_Status;
      Ignored := Hostkit.Fs.Delete_File (Out_Path);
      Ignored := Hostkit.Fs.Delete_File (Err_Path);
      Ignored := Hostkit.Fs.Delete_Empty_Directory (Folder);
      return Outcome.Started and then not Outcome.Timed_Out;
   end Run;

   --  Text without the white space around it.
   function Trimmed (Text : String) return String is
      Space : constant Ada.Strings.Maps.Character_Set :=
        Ada.Strings.Maps.To_Set (" " & Ada.Characters.Latin_1.LF & Ada.Characters.Latin_1.CR
                                 & Ada.Characters.Latin_1.HT);
   begin
      return Ada.Strings.Fixed.Trim (Text, Space, Space);
   end Trimmed;

   function Is_Folder (Path : String) return Boolean is
     (Path /= "" and then Hostkit.Fs."=" (Hostkit.Fs.Kind_Of (Path), Hostkit.Fs.Directory_Entry));

   function Connect
     (Address : String;
      Folder  : out UString;
      Detail  : out UString)
      return Connect_Status is separate;

end Hostkit.Network_Places;
