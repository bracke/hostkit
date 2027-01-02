with Hostkit.Secrets;
with Hostkit.Signals;
separate (Hostkit_Suite)
--  Secrets kept, found, replaced and forgotten. On Linux in a keyring of
--  the test's own: a private session bus and a GNOME Keyring on it, whose
--  login keyring it makes and unlocks, so the user's keyring is never
--  touched or asked to unlock; skipped where GNOME Keyring or D-Bus is
--  not installed. Elsewhere in the system's store, under a service name of
--  the test's own that it removes again.
procedure Test_Secrets_Are_Kept
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   use type Hostkit.Secrets.Outcome;
   use type Hostkit.Spawn.Spawn_Outcome, Hostkit.Descriptors.Transfer_Outcome;
   package S renames Hostkit.Secrets;
   package D renames Hostkit.Descriptors;

   Linux : constant Boolean := Ada.Directories.Exists ("/proc/self");
   Bus_Program : constant String := (if Linux then Hostkit.Process.Locate ("dbus-daemon") else "");
   Keyring_Program : constant String := (if Linux then Hostkit.Process.Locate ("gnome-keyring-daemon") else "");
   Place : constant String := Ada.Directories.Current_Directory & "/obj/secrets-test";
   Address : constant String := "unix:path=" & Place & "/bus";
   Bus, Keyring : Hostkit.Spawn.Process_Handle;
   Old_Address : constant String := Ada.Environment_Variables.Value ("DBUS_SESSION_BUS_ADDRESS", "");
   Service : constant String := "hostkit-test-" & Ada.Strings.Fixed.Trim
     (Natural (Ada.Calendar.Seconds (Ada.Calendar.Clock))'Image, Ada.Strings.Left);

   procedure Add (List : in out Hostkit.String_Vectors.Vector; Item : String) is
   begin
      List.Append (To_Unbounded_String (Item));
   end Add;

   procedure End_Process (Child : in out Hostkit.Spawn.Process_Handle) is
      Result : Hostkit.Spawn.Status;
      pragma Warnings (Off, Result);
   begin
      if Hostkit.Spawn.Is_Valid (Child) then
         if Hostkit.Signals.Send_To_Process (Hostkit.Spawn.Process_Id (Child), Hostkit.Signals.Signal_Terminate)
           and then Hostkit.Spawn.Wait (Child, Hostkit.Spawn.Wait_Block, Result)
         then
            null;
         end if;
         Hostkit.Spawn.Release (Child);
      end if;
   end End_Process;

   procedure Clean_Up is
   begin
      End_Process (Keyring);
      End_Process (Bus);
      if Linux then
         Ada.Environment_Variables.Set ("DBUS_SESSION_BUS_ADDRESS", Old_Address);
         if Ada.Directories.Exists (Place) then
            Ada.Directories.Delete_Tree (Place);
         end if;
      end if;
   end Clean_Up;

   --  A private bus with no services of its own, and a keyring on it.
   function Start_Private return Boolean is
      Config : Ada.Text_IO.File_Type;
      Options : Hostkit.Spawn.Options;
      Input : D.Pipe_Ends;
      Last : Ada.Streams.Stream_Element_Offset;
      Password : constant Ada.Streams.Stream_Element_Array (1 .. 5) := [116, 101, 115, 116, 10];
      Args : Hostkit.String_Vectors.Vector;
   begin
      if Ada.Directories.Exists (Place) then
         Ada.Directories.Delete_Tree (Place);
      end if;
      Ada.Directories.Create_Path (Place & "/data");
      Ada.Directories.Create_Path (Place & "/run");
      Assert (Hostkit.Fs.Make_Private (Place & "/run"), "the runtime folder the owner's own");
      Ada.Directories.Create_Path (Place & "/config");
      Ada.Text_IO.Create (Config, Ada.Text_IO.Out_File, Place & "/bus.conf");
      Ada.Text_IO.Put_Line (Config, "<busconfig><type>session</type><listen>" & Address & "</listen>"
                            & "<auth>EXTERNAL</auth>"
                            & "<policy context=""default""><allow send_destination=""*"" eavesdrop=""true""/>"
                            & "<allow eavesdrop=""true""/><allow own=""*""/></policy></busconfig>");
      Ada.Text_IO.Close (Config);
      Add (Args, "--config-file=" & Place & "/bus.conf");
      Add (Args, "--nofork");
      Add (Args, "--nopidfile");
      if Hostkit.Spawn.Start (Bus_Program, Args, Options, Bus) /= Hostkit.Spawn.Spawn_Ok then
         return False;
      end if;
      for Step in 1 .. 200 loop
         exit when Ada.Directories.Exists (Place & "/bus");
         delay 0.025;
      end loop;
      Args.Clear;
      Add (Args, "--foreground");
      Add (Args, "--components=secrets");
      Add (Args, "--unlock");
      Assert (D.Create_Pipe (Input) and then D.Set_Inheritable (Input.Read_End, True), "a pipe for the password");
      Options.Input := Input.Read_End;
      Options.Replace_Environment := True;
      Add (Options.Environment, "DBUS_SESSION_BUS_ADDRESS=" & Address);
      Add (Options.Environment, "HOME=" & Place);
      Add (Options.Environment, "XDG_DATA_HOME=" & Place & "/data");
      Add (Options.Environment, "XDG_CONFIG_HOME=" & Place & "/config");
      Add (Options.Environment, "XDG_RUNTIME_DIR=" & Place & "/run");
      Add (Options.Environment, "PATH=/usr/bin:/bin");
      if Hostkit.Spawn.Start (Keyring_Program, Args, Options, Keyring) /= Hostkit.Spawn.Spawn_Ok then
         D.Close (Input.Read_End);
         D.Close (Input.Write_End);
         return False;
      end if;
      D.Close (Input.Read_End);
      Assert (D.Write (Input.Write_End, Password, Last) = D.Transfer_Ok, "the password given");
      D.Close (Input.Write_End);
      Ada.Environment_Variables.Set ("DBUS_SESSION_BUS_ADDRESS", Address);
      for Step in 1 .. 200 loop
         exit when S.Available;
         delay 0.05;
      end loop;
      return S.Available;
   end Start_Private;

   Found : Unbounded_String;
   Result : S.Outcome;
   A_Ring : constant String := Character'Val (16#C3#) & Character'Val (16#A5#);
   Long : constant String := [1 .. S.Max_Secret => 'k'];
begin
   if Linux then
      if Bus_Program = "" or else Keyring_Program = "" then
         Hostkit_Test_Skips.Skip ("Test_Secrets_Are_Kept", "needs dbus-daemon and gnome-keyring-daemon");
         return;
      end if;
   end if;
   begin
      if Linux then
         Assert (Start_Private, "a private keyring answers");
      end if;
      Assert (S.Available, "a keyring answers");
      S.Find (Service, "reader", Found, Result);
      Assert (Result = S.Not_Found and then Length (Found) = 0, "nothing kept yet:" & Result'Image);
      Assert (S.Forget (Service, "reader") = S.Not_Found, "nothing to forget");
      Assert (S.Save (Service, "reader", "first " & A_Ring, "Hostkit test") = S.Done, "kept");
      S.Find (Service, "reader", Found, Result);
      Assert (Result = S.Done and then To_String (Found) = "first " & A_Ring, "found as it was kept: "
              & To_String (Found));
      S.Find (Service, "another", Found, Result);
      Assert (Result = S.Not_Found, "another account has none");
      Assert (S.Save (Service, "reader", Long) = S.Done, "replaced, by the longest there may be");
      S.Find (Service, "reader", Found, Result);
      Assert (Result = S.Done and then To_String (Found) = Long, "the replacement found, and only it");
      Assert (S.Save (Service, "reader", Long & "k") = S.Failed, "a secret too long is refused");
      Assert (S.Save (Service, "", "x") = S.Failed and then S.Save ("", "reader", "x") = S.Failed
              and then S.Save (Service, "reader", "") = S.Failed, "an empty name or secret is refused");
      Assert (S.Save (Service, "line" & ASCII.LF, "x") = S.Failed, "a control character in a name is refused");
      Assert (S.Forget (Service, "reader") = S.Done, "forgotten");
      S.Find (Service, "reader", Found, Result);
      Assert (Result = S.Not_Found, "gone");
      if Linux and then Hostkit.Process.Locate ("busctl") /= "" then
         --  Locked: the keyring's own prompt is asked for, and where it has
         --  none to show (no prompter on this private bus) the secret is
         --  refused at once, not waited for.
         declare
            Args : Hostkit.String_Vectors.Vector;
            Status : Integer;
            Started : constant Ada.Calendar.Time := Ada.Calendar.Clock;
            use type Ada.Calendar.Time;
         begin
            Assert (S.Save (Service, "reader", "locked away") = S.Done, "kept again");
            Add (Args, "--address=" & Address);
            Add (Args, "call");
            Add (Args, "org.freedesktop.secrets");
            Add (Args, "/org/freedesktop/secrets");
            Add (Args, "org.freedesktop.Secret.Service");
            Add (Args, "Lock");
            Add (Args, "ao");
            Add (Args, "1");
            Add (Args, "/org/freedesktop/secrets/collection/login");
            Assert (Hostkit.Process.Run (Hostkit.Process.Locate ("busctl"), Args, Status) and then Status = 0,
                    "the keyring locked");
            S.Find (Service, "reader", Found, Result);
            Assert (Result in S.Denied | S.Failed and then Length (Found) = 0,
                    "a locked keyring that cannot ask gives nothing:" & Result'Image);
            Assert (S.Save (Service, "reader", "x") in S.Denied | S.Failed, "nor keeps anything");
            Assert (Ada.Calendar.Clock - Started < 20.0, "and says so without waiting for a prompt");
         end;
      end if;
      if Linux then
         --  With the keyring gone, none answers and nothing hangs.
         End_Process (Keyring);
         Assert (not S.Available, "no keyring once it has gone");
         S.Find (Service, "reader", Found, Result);
         Assert (Result = S.Unavailable, "none to ask:" & Result'Image);
      end if;
   exception
      when others =>
         if not Linux then
            Result := S.Forget (Service, "reader");
         end if;
         Clean_Up;
         raise;
   end;
   Clean_Up;
end Test_Secrets_Are_Kept;
