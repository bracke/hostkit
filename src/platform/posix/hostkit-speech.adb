with Ada.Directories;
with Ada.Streams.Stream_IO;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Hostkit.Fs;
with Hostkit.Host;
with Hostkit.Process;
with Hostkit.Speech.Voices;
with Hostkit.Signals;
with Hostkit.Spawn;

--  Linux and macOS speak through a program started here as a child: Speaking is whether it
--  still runs.
package body Hostkit.Speech is

   use Ada.Strings.Unbounded;
   use type Hostkit.Host.Kind;
   use type Hostkit.Spawn.Spawn_Outcome;
   use type Hostkit.Spawn.Wait_State;

   Child : Hostkit.Spawn.Process_Handle;
   Running : Boolean := False;
   Last_Failed : Boolean := False;
   Stand_In : Unbounded_String;

   --  macOS: the voices say -v ? lists, asked once.
   Listed : Boolean := False;
   Listing : Unbounded_String;

   --  What say -v ? prints, "" where it cannot be had.
   function Voice_Listing return String is
   begin
      if Listed then
         return To_String (Listing);
      end if;
      Listed := True;
      declare
         Folder : constant String := Hostkit.Fs.Create_Temporary_Directory ("hostkit-voices");
      begin
         if Folder = "" then
            return "";
         end if;
         declare
            Output : constant String := Ada.Directories.Compose (Folder, "voices.txt");
            Arguments : String_Vectors.Vector;
            Outcome : Hostkit.Process.Process_Outcome;
         begin
            Arguments.Append (To_Unbounded_String ("-v"));
            Arguments.Append (To_Unbounded_String ("?"));
            Outcome := Hostkit.Process.Run_Captured
              ("/usr/bin/say", Arguments, Stdout_Path => Output, Timeout_Ms => 10_000);
            if Outcome.Started and then not Outcome.Timed_Out and then Outcome.Exit_Status = 0
              and then Ada.Directories.Exists (Output) and then Ada.Directories.Size (Output) in 1 .. 1_000_000
            then
               declare
                  File : Ada.Streams.Stream_IO.File_Type;
                  Text : String (1 .. Natural (Ada.Directories.Size (Output)));
               begin
                  Ada.Streams.Stream_IO.Open (File, Ada.Streams.Stream_IO.In_File, Output);
                  String'Read (Ada.Streams.Stream_IO.Stream (File), Text);
                  Ada.Streams.Stream_IO.Close (File);
                  Listing := To_Unbounded_String (Text);
               end;
            end if;
         exception
            when others =>
               null;
         end;
         begin
            Ada.Directories.Delete_Tree (Folder);
         exception
            when others =>
               null;
         end;
      end;
      return To_String (Listing);
   end Voice_Listing;

   procedure Use_Program (Program : String) is
   begin
      Stand_In := To_Unbounded_String (Program);
   end Use_Program;

   --  The program, named on PATH or by path, run to its end; whether it started.
   function Run (Program : String; Arguments : String_Vectors.Vector) return Boolean is
      Item : Hostkit.Spawn.Process_Handle;
      Result : Hostkit.Spawn.Status;
      Waited : Boolean;
      pragma Unreferenced (Waited);
   begin
      if Hostkit.Spawn.Start (Program, Arguments, (others => <>), Item) /= Hostkit.Spawn.Spawn_Ok then
         return False;
      end if;
      --  How it ended does not matter, only that it did.
      Waited := Hostkit.Spawn.Wait (Item, Hostkit.Spawn.Wait_Block, Result);
      Hostkit.Spawn.Release (Item);
      return True;
   end Run;

   function Speaking return Boolean is
      Result : Hostkit.Spawn.Status;
   begin
      if Running then
         if not Hostkit.Spawn.Wait (Child, Hostkit.Spawn.Wait_Poll, Result) then
            Last_Failed := True;
            Hostkit.Spawn.Release (Child);
            Running := False;
         elsif Result.State in Hostkit.Spawn.Wait_Exited | Hostkit.Spawn.Wait_Signalled
           | Hostkit.Spawn.Wait_Lost
         then
            Last_Failed := Result.State /= Hostkit.Spawn.Wait_Exited or else Result.Exit_Code /= 0;
            Hostkit.Spawn.Release (Child);
            Running := False;
         end if;
      end if;
      return Running;
   end Speaking;

   function Failed return Boolean is (not Speaking and then Last_Failed);

   procedure Stop is
      Result : Hostkit.Spawn.Status;
      Arguments : String_Vectors.Vector;
      --  Nothing more can be done where it does not end: it runs out.
      Ended, Stopped : Boolean;
      pragma Unreferenced (Ended, Stopped);
   begin
      if not Running then
         return;
      end if;
      Ended := Hostkit.Signals.Send_To_Process (Hostkit.Spawn.Process_Id (Child), Hostkit.Signals.Signal_Terminate)
        and then Hostkit.Spawn.Wait (Child, Hostkit.Spawn.Wait_Block, Result);
      Hostkit.Spawn.Release (Child);
      Running := False;
      Last_Failed := False;
      if Hostkit.Host.Current = Hostkit.Host.Linux and then Length (Stand_In) = 0 then
         --  Speech Dispatcher goes on with a message whose client has gone: stop it.
         Arguments.Append (To_Unbounded_String ("-S"));
         Stopped := Run ("spd-say", Arguments);
      end if;
   end Stop;

   function Speak (Text : String; Language : String := ""; Rate : Speech_Rate := 100) return Boolean is
      function Image (Value : Integer) return String is (Ada.Strings.Fixed.Trim (Value'Image, Ada.Strings.Left));
      Arguments : String_Vectors.Vector;
      Plain_Language : constant Boolean := Language'Length in 1 .. 16
        and then (for all C of Language => C in 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-');
   begin
      Stop;
      Last_Failed := False;
      if Text'Length = 0 or else Text'Length > Max_Text or else (for some C of Text => C = ASCII.NUL) then
         return False;
      end if;
      if Length (Stand_In) > 0 then
         Arguments.Append (To_Unbounded_String (Text));
         Running := Hostkit.Spawn.Start (To_String (Stand_In), Arguments, (others => <>), Child)
           = Hostkit.Spawn.Spawn_Ok;
         return Running;
      end if;
      case Hostkit.Host.Current is
         when Hostkit.Host.Linux =>
            Arguments.Append (To_Unbounded_String ("-w"));
            if Rate /= 100 then
               Arguments.Append (To_Unbounded_String ("-r"));
               Arguments.Append (To_Unbounded_String (Image (Hostkit.Speech.Voices.Dispatcher_Rate (Rate))));
            end if;
            if Plain_Language then
               Arguments.Append (To_Unbounded_String ("-l"));
               Arguments.Append (To_Unbounded_String (Language));
            end if;
            Arguments.Append (To_Unbounded_String ("--"));
            Arguments.Append (To_Unbounded_String (Text));
            Running := Hostkit.Spawn.Start ("spd-say", Arguments, (others => <>), Child) = Hostkit.Spawn.Spawn_Ok;
         when Hostkit.Host.MacOS =>
            if Plain_Language then
               declare
                  Voice : constant String := Hostkit.Speech.Voices.Mac_Voice (Voice_Listing, Language);
               begin
                  if Voice /= "" then
                     Arguments.Append (To_Unbounded_String ("-v"));
                     Arguments.Append (To_Unbounded_String (Voice));
                  end if;
               end;
            end if;
            if Rate /= 100 then
               Arguments.Append (To_Unbounded_String ("-r"));
               Arguments.Append (To_Unbounded_String (Image (Hostkit.Speech.Voices.Say_Rate (Rate))));
            end if;
            Arguments.Append (To_Unbounded_String ("--"));
            Arguments.Append (To_Unbounded_String (Text));
            Running := Hostkit.Spawn.Start ("/usr/bin/say", Arguments, (others => <>), Child)
              = Hostkit.Spawn.Spawn_Ok;
         when Hostkit.Host.Windows | Hostkit.Host.Unsupported =>
            Running := False;
      end case;
      return Running;
   end Speak;

end Hostkit.Speech;
