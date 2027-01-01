with Ada.Strings.Unbounded;
with Ada.Calendar;
with Hostkit.Descriptors;
with Hostkit.Environment;
with Hostkit.Process;
with Hostkit.Signals;
with Hostkit.Spawn;

--  Wayland's and X11's clipboards are held by a program that answers the
--  programs pasting, for as long as the selection is its own. wl-copy and
--  xclip are such programs: each reads the picture from its standard input,
--  then leaves a copy of itself in the background serving it. Put hands the
--  PNG to wl-copy where Wayland runs (WAYLAND_DISPLAY), else to xclip under
--  X11 (DISPLAY), as image/png, and waits the few moments the one it
--  started takes to read it and go into the background.
package body Hostkit.Image_Clipboard is

   use type Ada.Calendar.Time;
   use type Ada.Streams.Stream_Element_Offset;
   use type Hostkit.Descriptors.Transfer_Outcome;
   use type Hostkit.Spawn.Spawn_Outcome;
   use type Hostkit.Spawn.Wait_State;

   --  The longest the program started is waited for, to read and to go.
   Longest_Wait : constant Duration := 5.0;

   --  The stand-in for tests (Use_Program), and its arguments.
   Stand_In, Stand_In_Arguments : Ada.Strings.Unbounded.Unbounded_String;

   procedure Use_Program (Program : String; Arguments : String := "") is
   begin
      Stand_In := Ada.Strings.Unbounded.To_Unbounded_String (Program);
      Stand_In_Arguments := Ada.Strings.Unbounded.To_Unbounded_String (Arguments);
   end Use_Program;

   function Put (Width, Height : Positive; Pixels, Png : Ada.Streams.Stream_Element_Array) return Boolean is
      pragma Unreferenced (Pixels);
      Wayland : constant Boolean := Hostkit.Environment.Value ("WAYLAND_DISPLAY", "") /= "";
      X11 : constant Boolean := Hostkit.Environment.Value ("DISPLAY", "") /= "";
      Testing : constant Boolean := Ada.Strings.Unbounded.Length (Stand_In) > 0;
      Copier : constant String :=
        (if Testing then Hostkit.Process.Locate (Ada.Strings.Unbounded.To_String (Stand_In))
         elsif Wayland and then Hostkit.Process.Locate ("wl-copy") /= "" then Hostkit.Process.Locate ("wl-copy")
         elsif X11 and then Hostkit.Process.Locate ("xclip") /= "" then Hostkit.Process.Locate ("xclip")
         else "");
      Arguments : String_Vectors.Vector;
      Pipe : Hostkit.Descriptors.Pipe_Ends;
      Child : Hostkit.Spawn.Process_Handle;
      Outcome : Hostkit.Spawn.Status;
      Before : Hostkit.Signals.Disposition := Hostkit.Signals.Disposition_Default;
      Kept : Boolean;
      Sent : Boolean := True;
      Next : Ada.Streams.Stream_Element_Offset := Png'First;
      Last : Ada.Streams.Stream_Element_Offset;
      Until_Time : Ada.Calendar.Time;
   begin
      if Png'Length = 0 or else Copier = "" or else Width * Height > Most_Pixels then
         return False;
      end if;
      if Testing then
         declare
            Given : constant String := Ada.Strings.Unbounded.To_String (Stand_In_Arguments);
            Start : Positive := Given'First;
         begin
            for I in Given'Range loop
               if Given (I) = ' ' or else I = Given'Last then
                  declare
                     Last : constant Natural := (if Given (I) = ' ' then I - 1 else I);
                  begin
                     if Last >= Start then
                        Arguments.Append (Ada.Strings.Unbounded.To_Unbounded_String (Given (Start .. Last)));
                     end if;
                  end;
                  Start := I + 1;
               end if;
            end loop;
         end;
      elsif Wayland and then Copier = Hostkit.Process.Locate ("wl-copy") then
         Arguments.Append (Ada.Strings.Unbounded.To_Unbounded_String ("--type"));
         Arguments.Append (Ada.Strings.Unbounded.To_Unbounded_String ("image/png"));
      else
         Arguments.Append (Ada.Strings.Unbounded.To_Unbounded_String ("-selection"));
         Arguments.Append (Ada.Strings.Unbounded.To_Unbounded_String ("clipboard"));
         Arguments.Append (Ada.Strings.Unbounded.To_Unbounded_String ("-t"));
         Arguments.Append (Ada.Strings.Unbounded.To_Unbounded_String ("image/png"));
         Arguments.Append (Ada.Strings.Unbounded.To_Unbounded_String ("-i"));
      end if;
      if not Hostkit.Descriptors.Create_Pipe (Pipe) then
         return False;
      end if;
      if not Hostkit.Descriptors.Set_Inheritable (Pipe.Read_End, True)
        or else Hostkit.Spawn.Start (Copier, Arguments, (Input => Pipe.Read_End, others => <>), Child)
          /= Hostkit.Spawn.Spawn_Ok
      then
         Hostkit.Descriptors.Close (Pipe.Read_End);
         Hostkit.Descriptors.Close (Pipe.Write_End);
         return False;
      end if;
      Hostkit.Descriptors.Close (Pipe.Read_End);
      --  A copier that stops reading must not end this program: SIGPIPE is
      --  ignored while the picture is written, then as it was. Nor must one
      --  that never reads hold it: the pipe does not block, and writing
      --  gives up at the deadline.
      Until_Time := Ada.Calendar.Clock + Longest_Wait;
      Sent := Hostkit.Descriptors.Set_Non_Blocking (Pipe.Write_End, True);
      Kept := Hostkit.Signals.Current_Disposition (Hostkit.Signals.Signal_Pipe, Before)
        and then Hostkit.Signals.Set_Disposition (Hostkit.Signals.Signal_Pipe, Hostkit.Signals.Disposition_Ignore);
      while Sent and then Next <= Png'Last loop
         case Hostkit.Descriptors.Write (Pipe.Write_End, Png (Next .. Png'Last), Last) is
            when Hostkit.Descriptors.Transfer_Ok =>
               Next := Last + 1;
            when Hostkit.Descriptors.Transfer_Interrupted =>
               null;
            when Hostkit.Descriptors.Transfer_Would_Block =>
               Sent := Ada.Calendar.Clock <= Until_Time;
               delay 0.005;
            when others =>
               Sent := False;
         end case;
      end loop;
      Hostkit.Descriptors.Close (Pipe.Write_End);
      if Kept and then not Hostkit.Signals.Set_Disposition (Hostkit.Signals.Signal_Pipe, Before) then
         null;  --  The disposition stays ignored: harmless.
      end if;
      loop
         if not Hostkit.Spawn.Wait (Child, Hostkit.Spawn.Wait_Poll, Outcome) then
            Hostkit.Spawn.Release (Child);
            return False;
         end if;
         exit when Outcome.State /= Hostkit.Spawn.Wait_Running;
         if Ada.Calendar.Clock > Until_Time then
            --  Serving in the foreground once it read it all: it holds the
            --  clipboard while it runs.
            Hostkit.Spawn.Release (Child);
            return Sent;
         end if;
         delay 0.02;
      end loop;
      return Sent and then Outcome.State = Hostkit.Spawn.Wait_Exited and then Outcome.Exit_Code = 0;
   end Put;

end Hostkit.Image_Clipboard;
