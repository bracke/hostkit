with Ada.Command_Line;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;

with GNAT.OS_Lib;

with Project_Tools.Alire_Manifests;
with Project_Tools.Files;
with Project_Tools.Lanes;
with Project_Tools.Processes;
with Project_Tools.Text;
with Project_Tools.Tree_Checks;

procedure Check_Hostkit is
   use Ada.Text_IO;

   Build_Command : constant String := "alr --non-interactive build";
   GNAT_Version_Check_Command : constant String := "alr exec -- gnatls --version";
   Tests_Run_Command : constant String := "./bin/hostkit_tests";

   function Root_Directory return String is
      Current : constant String := Ada.Directories.Current_Directory;
   begin
      if Ada.Directories.Exists (Current & "/hostkit.gpr") then
         return Current;
      elsif Ada.Directories.Exists (Current & "/../hostkit.gpr") then
         return Ada.Directories.Full_Name (Current & "/..");
      else
         Put_Line (Standard_Error, "hostkit root not found from " & Current);
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
         raise Program_Error;
      end if;
   end Root_Directory;

   Root   : constant String := Root_Directory;
   Errors : Natural := 0;

   procedure Error (Message : String) is
   begin
      Errors := Errors + 1;
      Put_Line (Standard_Error, "error: " & Message);
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end Error;

   procedure Require_Alire_GNAT_15 is
      Output : constant String :=
        Project_Tools.Processes.Shell_Output
          ("cd " & Project_Tools.Processes.Shell_Quote (Root) & " && " & GNAT_Version_Check_Command);
   begin
      Put_Line ("");
      Put_Line ("==> verify Alire-selected GNAT 15 toolchain");

      if Output = "" then
         Error ("alr exec -- gnatls --version failed");
      elsif Project_Tools.Text.Contains (Output, "GNATLS 15.") = False then
         Error ("hostkit must build with Alire-selected GNAT 15, got: " & Output);
      end if;
   end Require_Alire_GNAT_15;

   --  Whether a subunit of the body at Path -- a Stem-*.adb beside it that is
   --  "separate" -- holds Pattern: a body split into subunits still makes
   --  the calls its subunits make.
   function Subunit_Contains (Path : String; Pattern : String) return Boolean is
      Search : Ada.Directories.Search_Type;
      Item   : Ada.Directories.Directory_Entry_Type;
      Found  : Boolean := False;
   begin
      if Ada.Directories.Extension (Path) /= "adb" or else not Ada.Directories.Exists (Path) then
         return False;
      end if;
      Ada.Directories.Start_Search
        (Search,
         Ada.Directories.Containing_Directory (Path),
         Ada.Directories.Base_Name (Path) & "-*.adb");
      while not Found and then Ada.Directories.More_Entries (Search) loop
         Ada.Directories.Get_Next_Entry (Search, Item);
         declare
            Subunit : constant String := Ada.Directories.Full_Name (Item);
         begin
            Found := Project_Tools.Files.File_Contains (Subunit, "separate (")
              and then Project_Tools.Files.File_Contains (Subunit, Pattern);
         end;
      end loop;
      Ada.Directories.End_Search (Search);
      return Found;
   end Subunit_Contains;

   procedure Require_Text (Relative_Path : String; Pattern : String; Message : String) is
   begin
      if not Subunit_Contains (Root & "/" & Relative_Path, Pattern) then
         Project_Tools.Files.Require_Contains (Root & "/" & Relative_Path, Pattern, Message);
      end if;
   end Require_Text;

   procedure Require_GNAT_15_Manifest (Relative_Path : String) is
   begin
      Require_Text
        (Relative_Path,
         "gnat_native = ""=15.2.1""",
         Relative_Path & " must pin gnat_native = ""=15.2.1""");
   end Require_GNAT_15_Manifest;

   procedure Run_Command (Label : String; Dir : String; Command : String) is
      Status : Integer;
   begin
      Put_Line ("");
      Put_Line ("==> " & Label);

      Status := Project_Tools.Processes.Run_Shell_In_Directory (Dir, Command);
      if Status /= 0 then
         Error (Label & " failed with status" & Integer'Image (Status));
      end if;
   end Run_Command;

   --  Every per-OS body must actually bind its host's API.
   --
   --  A body that has quietly become a stub still compiles, still passes the
   --  Linux suite, and answers exactly the "not available" that a genuinely
   --  absent facility answers -- so nothing catches it except naming the import
   --  that has to be there. These are the calls this crate exists to make; if
   --  one is removed, that is a decision to take deliberately and to change here.
   procedure Require_Binding (Relative_Path : String; Host_Call : String) is
   begin
      --  Match the import itself, not merely the name somewhere in the file.
      --  The first version of this looked for the quoted name alone and was
      --  satisfied by the diagnostic string in Current -- so renaming the actual
      --  External_Name passed the check. A guardrail that cannot fail is worse
      --  than none, because it reads as coverage.
      Require_Text
        (Relative_Path,
         "External_Name => """ & Host_Call & """",
         Relative_Path & " must bind " & Host_Call);
   end Require_Binding;

   --  A Windows call several bodies make is bound once, in Hostkit.Win32,
   --  and the body calls it from there. Both halves are required: the
   --  binding, and the body calling it by its Ada name, Ada_Call.
   procedure Require_Win32_Call (Relative_Path : String; Host_Call : String; Ada_Call : String) is
   begin
      Require_Binding ("src/platform/windows/hostkit-win32.ads", Host_Call);
      Require_Text
        (Relative_Path,
         Ada_Call,
         Relative_Path & " must call " & Host_Call & " (Hostkit.Win32." & Ada_Call & ")");
   end Require_Win32_Call;

   --  A unit with per-OS bodies needs one for every host, or the build for the
   --  missing host fails -- and it fails on that host's runner, not here. A
   --  body in src/platform/posix is Linux's and macOS's both, so it needs a
   --  Windows and an unsupported one beside it, and must not also be in the
   --  Linux or macOS folder: two bodies of one unit in one build is an error
   --  only the host building both can see. A unit whose spec sits beside its
   --  body (Hostkit.Posix) belongs to those hosts alone and needs no others;
   --  so does a subunit ("separate (Parent)"), which is part of the Linux and
   --  macOS parent bodies that declare it separate and of no other host's.
   procedure Require_A_Body_Per_Host is
      type Host_List is array (Positive range <>) of Unbounded_String;

      --  Every body in From must have a namesake in each of Needed and none
      --  in any of Refused.
      procedure Require (From : String; Needed : Host_List; Refused : Host_List) is
         Search : Ada.Directories.Search_Type;
         Item   : Ada.Directories.Directory_Entry_Type;
      begin
         Ada.Directories.Start_Search
           (Search, Root & "/src/platform/" & From, "*.adb");

         while Ada.Directories.More_Entries (Search) loop
            Ada.Directories.Get_Next_Entry (Search, Item);

            declare
               Name : constant String := Ada.Directories.Simple_Name (Item);
               Own_Unit : constant Boolean :=
                 Ada.Directories.Exists
                   (Root & "/src/platform/" & From & "/" & Name (Name'First .. Name'Last - 1) & "s")
                 or else Ada.Strings.Fixed.Index
                   (Project_Tools.Files.Read_Raw_File (Root & "/src/platform/" & From & "/" & Name),
                    "separate (") > 0;
            begin
               for Host of Needed loop
                  exit when Own_Unit;
                  if not Ada.Directories.Exists
                           (Root & "/src/platform/" & To_String (Host) & "/" & Name)
                  then
                     Error
                       (Name & " has a " & From & " body but none for "
                        & To_String (Host) & "; every host needs one");
                  end if;
               end loop;

               for Host of Refused loop
                  if Ada.Directories.Exists
                       (Root & "/src/platform/" & To_String (Host) & "/" & Name)
                  then
                     Error
                       (Name & " has a " & From & " body and a "
                        & To_String (Host) & " one; " & To_String (Host)
                        & " builds both");
                  end if;
               end loop;
            end;
         end loop;

         Ada.Directories.End_Search (Search);
      end Require;
   begin
      Require
        ("linux",
         [To_Unbounded_String ("macos"),
          To_Unbounded_String ("windows"),
          To_Unbounded_String ("unsupported")],
         []);
      Require
        ("posix",
         [To_Unbounded_String ("windows"),
          To_Unbounded_String ("unsupported")],
         [To_Unbounded_String ("linux"),
          To_Unbounded_String ("macos")]);
   end Require_A_Body_Per_Host;

   --  And every one of those bodies must parse, here, whatever host this is.
   --
   --  A body for another host is compiled only on that host's runner, so a
   --  syntax error in it survives every build and every check on this one and
   --  fails there. That is not hypothetical: `function Separator return
   --  Character is ('\\');` sat in the Windows body -- a C escape, and Ada
   --  literals carry no escapes, so it was two characters where one was meant
   --  and not a character literal at all. It stopped every Windows build of
   --  this crate, and of everything that pins it, until somebody read the
   --  runner's log.
   --
   --  The compiler is asked for a syntax check only (-gnats), so this needs
   --  no target, no runtime and no dependencies of the unit: it answers the
   --  one question a foreign body can be asked from here, and answers it in
   --  about a second.
   --  The toolchain's gcc, found on the PATH Alire gives this crate, so the parses can run side by side:
   --  concurrent "alr exec" runs collide in Alire's workspace. "" when it cannot be found.
   function Toolchain_GCC (Alr : String) return String is
      Status : aliased Integer := -1;
      Output : constant String :=
        Project_Tools.Processes.Command_Output
          (Alr, GNAT.OS_Lib.Argument_List'[new String'("-n"), new String'("printenv"), new String'("--unix")],
           Status => Status'Access);
      Key    : constant String := "export PATH=""";
      First  : constant Natural := Ada.Strings.Fixed.Index (Output, Key);
   begin
      if Status /= 0 or else First = 0 then
         return "";
      end if;
      declare
         From : constant Positive := First + Key'Length;
         Stop : constant Natural := Ada.Strings.Fixed.Index (Output (From .. Output'Last), """");
         Old  : constant String :=
           (if Ada.Environment_Variables.Exists ("PATH") then Ada.Environment_Variables.Value ("PATH") else "");
         use type GNAT.OS_Lib.String_Access;
         Found : GNAT.OS_Lib.String_Access;
      begin
         if Stop = 0 then
            return "";
         end if;
         Ada.Environment_Variables.Set ("PATH", Output (From .. Stop - 1));
         Found := GNAT.OS_Lib.Locate_Exec_On_Path ("gcc");
         Ada.Environment_Variables.Set ("PATH", Old);
         if Found = null then
            return "";
         end if;
         declare
            Path : constant String := Found.all;
         begin
            GNAT.OS_Lib.Free (Found);
            return Path;
         end;
      end;
   end Toolchain_GCC;

   procedure Require_Every_Host_Body_Parses is
      Alr : constant String :=
        Project_Tools.Processes.Locate_Command ("alr");

      Hosts : constant array (1 .. 5) of Unbounded_String :=
        [To_Unbounded_String ("linux"),
         To_Unbounded_String ("posix"),
         To_Unbounded_String ("macos"),
         To_Unbounded_String ("windows"),
         To_Unbounded_String ("unsupported")];
   begin
      Put_Line ("");
      Put_Line ("==> syntax-check every host body");

      if Alr = "" then
         Error ("no alr on the path, so no host body could be parsed");
         return;
      end if;

      --  Every body is parsed on its own, side by side: one gcc each, so a run takes a fraction of the time.
      declare
         GCC   : constant String := Toolchain_GCC (Alr);
         Count : Natural := 0;
      begin
         if GCC = "" then
            Error ("the toolchain's gcc was not found on the PATH alr printenv gives");
            return;
         end if;
         for Pass in 1 .. 2 loop
            declare
               Jobs   : Project_Tools.Lanes.Job_List (1 .. Count);
               Next   : Natural := 0;
            begin
               for Host of Hosts loop
                  declare
                     Where  : constant String := Root & "/src/platform/" & To_String (Host);
                     Search : Ada.Directories.Search_Type;
                     Item   : Ada.Directories.Directory_Entry_Type;
                  begin
                     if Ada.Directories.Exists (Where) then
                        Ada.Directories.Start_Search (Search, Where, "*.ad[sb]");
                        while Ada.Directories.More_Entries (Search) loop
                           Ada.Directories.Get_Next_Entry (Search, Item);
                           Next := Next + 1;
                           if Pass = 2 then
                              Jobs (Next) :=
                                Project_Tools.Lanes.Job_Of
                                  (To_String (Host) & "/" & Ada.Directories.Simple_Name (Item), GCC,
                                   [To_Unbounded_String ("-c"),
                                    To_Unbounded_String ("-gnats"), To_Unbounded_String ("-gnat2022"),
                                    To_Unbounded_String ("-x"), To_Unbounded_String ("ada"),
                                    To_Unbounded_String (Where & "/" & Ada.Directories.Simple_Name (Item))]);
                           end if;
                        end loop;
                        Ada.Directories.End_Search (Search);
                     end if;
                  end;
               end loop;
               if Pass = 1 then
                  Count := Next;
               else
                  Ada.Directories.Set_Directory (Root);
                  declare
                     Results : constant Project_Tools.Lanes.Result_List :=
                       Project_Tools.Lanes.Run_Side_By_Side (Jobs, At_Once => 8, Failures_Only => True);
                  begin
                     for Index in Jobs'Range loop
                        if not Results (Index) then
                           Error
                             ("src/platform/" & To_String (Jobs (Index).Label)
                              & " does not parse; it would fail on that host's runner and nowhere else");
                        end if;
                     end loop;
                  end;
               end if;
            end;
         end loop;
      end;
   end Require_Every_Host_Body_Parses;

   --  No Linux body may spell O_NOFOLLOW or O_DIRECTORY as a number. Their
   --  values differ by machine -- arm, powerpc and m68k have their own, and
   --  there the x86 numbers are O_LARGEFILE and O_DIRECT -- so a literal
   --  silently follows a final link on those machines. Four bodies did, and
   --  nothing on an x86 runner could tell. Hostkit.Linux_Abi picks them.
   procedure Require_Machine_Open_Flags is
      Search : Ada.Directories.Search_Type;
      Item   : Ada.Directories.Directory_Entry_Type;
   begin
      Ada.Directories.Start_Search
        (Search, Root & "/src/platform/linux", "*.adb");
      while Ada.Directories.More_Entries (Search) loop
         Ada.Directories.Get_Next_Entry (Search, Item);
         declare
            Name : constant String := Ada.Directories.Simple_Name (Item);
            File : File_Type;
            Line_Number : Natural := 0;
         begin
            Open (File, In_File, Ada.Directories.Full_Name (Item));
            while not End_Of_File (File) loop
               declare
                  Line   : constant String := Get_Line (File);
                  Assign : constant Natural := Ada.Strings.Fixed.Index (Line, ":= ");
               begin
                  Line_Number := Line_Number + 1;
                  if (Ada.Strings.Fixed.Index (Line, "O_Nofollow") > 0
                      or else Ada.Strings.Fixed.Index (Line, "O_Directory") > 0)
                    and then Assign > 0
                    and then Assign + 3 <= Line'Last
                    and then Line (Assign + 3) in '0' .. '9'
                  then
                     Error
                       ("src/platform/linux/" & Name & ":"
                        & Ada.Strings.Fixed.Trim (Natural'Image (Line_Number), Ada.Strings.Both)
                        & " spells an open flag that differs by machine as a number;"
                        & " take it from Hostkit.Linux_Abi");
                  end if;
               end;
            end loop;
            Close (File);
         end;
      end loop;
      Ada.Directories.End_Search (Search);
   end Require_Machine_Open_Flags;

   procedure Check_Generated_Artifacts is
      Hygiene_Errors : Natural := 0;
   begin
      Project_Tools.Tree_Checks.Check_No_Generated_Python (Hygiene_Errors, Root & "/src");
      Project_Tools.Tree_Checks.Check_No_Generated_Python (Hygiene_Errors, Root & "/tests/src");
      Errors := Errors + Hygiene_Errors;
   end Check_Generated_Artifacts;

begin
   Project_Tools.Processes.Require_Command ("alr", "alr executable not found on PATH");
   Require_Alire_GNAT_15;

   --  The published crate must not carry sibling path pins.
   Project_Tools.Alire_Manifests.Require_Pin_Free_Crate_Manifest
     (Root & "/alire.toml", "hostkit");
   Require_GNAT_15_Manifest ("alire.toml");
   Require_GNAT_15_Manifest ("tests/alire.toml");
   Require_GNAT_15_Manifest ("tools/alire.toml");
   Require_GNAT_15_Manifest ("check_hostkit/alire.toml");

   Project_Tools.Files.Require_Files
     ([To_Unbounded_String (Root & "/README.md"),
       To_Unbounded_String (Root & "/CLAUDE.md"),
       To_Unbounded_String (Root & "/AGENTS.md"),
       To_Unbounded_String (Root & "/hostkit.gpr"),
       To_Unbounded_String (Root & "/src/hostkit.ads"),
       To_Unbounded_String (Root & "/tests/alire.toml"),
       To_Unbounded_String (Root & "/tests/hostkit_tests.gpr"),

       --  What changed, for the consumers that pin this crate by path and
       --  therefore by commit. Required rather than encouraged: until there
       --  is a tag, a consumer's release records a hostkit commit, and the
       --  only way to know what came with it is a file that says.
       To_Unbounded_String (Root & "/CHANGELOG.md")],
      "required hostkit release file missing");

   --  The on-ramp docs must actually carry the crate's contract and how to work it.
   Require_Text
     ("README.md", "alr build",
      "README must document the build command");
   Require_Text
     ("README.md", "hostkit_tests",
      "README must document how to run the test suite");
   Require_Text
     ("README.md", "because the host differs",
      "README must state the inclusion rule (does it differ because the host differs?)");
   Require_Text
     ("README.md", "not optional",
      "README must document that tri-platform CI is mandatory");
   Require_Text
     ("AGENTS.md", "because the host differs",
      "AGENTS.md must carry the inclusion rule for agents");
   Require_Text
     ("AGENTS.md", "Cannot tell",
      "AGENTS.md must carry the ""cannot tell is not fine"" contract");

   Require_A_Body_Per_Host;
   Require_Every_Host_Body_Parses;
   Require_Machine_Open_Flags;

   --  The host calls, per body. Grouped by what they are for rather than by
   --  host, because the point of each row is that the same question is answered
   --  by a different call on each one.
   --
   --  Directory-change notification.
   Require_Binding ("src/platform/linux/hostkit-watch.adb", "inotify_init1");
   Require_Binding ("src/platform/linux/hostkit-watch.adb", "inotify_add_watch");
   Require_Binding ("src/platform/macos/hostkit-watch.adb", "kqueue");
   Require_Binding ("src/platform/macos/hostkit-watch.adb", "kevent");
   Require_Binding ("src/platform/windows/hostkit-watch.adb", "FindFirstChangeNotificationW");

   --  File metadata: what the filesystem says about a file.
   Require_Binding ("src/platform/linux/hostkit-metadata.adb", "statx");
   Require_Binding ("src/platform/linux/hostkit-metadata.adb", "statvfs");
   --  The stat family's link names differ by architecture (Intel needs the
   --  $INODE64 entry points, Apple silicon has only the plain ones), so the
   --  import names a per-architecture Darwin_Symbols constant.
   Require_Text
     ("src/platform/macos/hostkit-metadata.adb",
      "External_Name => Hostkit.Darwin_Symbols.Statfs",
      "src/platform/macos/hostkit-metadata.adb must bind Darwin_Symbols.Statfs");
   Require_Text
     ("src/platform/macos/x86_64/hostkit-darwin_symbols.ads",
      "Statfs  : constant String := ""statfs$INODE64"";",
      "Intel macOS must bind statfs$INODE64");
   Require_Text
     ("src/platform/macos/arm64/hostkit-darwin_symbols.ads",
      "Statfs  : constant String := ""statfs"";",
      "Apple silicon macOS must bind statfs");
   Require_Binding ("src/platform/windows/hostkit-metadata.adb", "GetDiskFreeSpaceExW");
   Require_Win32_Call ("src/platform/windows/hostkit-metadata.adb", "GetFileAttributesExW", "Get_File_Attributes_Ex");

   --  Ownership. The Windows pair is what makes Metadata.Set_Ownership a
   --  different operation from Fs.Set_Owner, so losing it is losing a feature
   --  rather than losing a duplicate -- which is exactly what happened once.
   Require_Binding ("src/platform/linux/hostkit-metadata.adb", "chown");
   Require_Binding ("src/platform/macos/hostkit-metadata.adb", "chown");
   Require_Binding ("src/platform/windows/hostkit-metadata.adb", "GetNamedSecurityInfoW");
   Require_Binding ("src/platform/windows/hostkit-metadata.adb", "SetNamedSecurityInfoW");

   --  The host's own trash. Linux deliberately binds nothing: the freedesktop
   --  trash is a filesystem layout for the caller to write, not a call to make.
   Require_Binding ("src/platform/windows/hostkit-trash.adb", "CoCreateInstance");
   Require_Binding ("src/platform/windows/hostkit-trash.adb", "SHCreateItemFromParsingName");
   Require_Binding ("src/platform/windows/hostkit-trash.adb", "SHChangeNotify");
   Require_Win32_Call ("src/platform/windows/hostkit-trash.adb", "GetVolumePathNameW", "Get_Volume_Path_Name");
   --  The user's SID text names their folder in each bin; it is read once,
   --  in Hostkit.Win32, which Private_Paths' owner text shares.
   Require_Binding ("src/platform/windows/hostkit-win32.adb", "ConvertSidToStringSidW");
   Require_Text
     ("src/platform/windows/hostkit-trash.adb", "Current_User_Sid_Text",
      "src/platform/windows/hostkit-trash.adb must read the SID through Hostkit.Win32.Current_User_Sid_Text");
   Require_Binding ("src/platform/windows/hostkit-shell_paths.adb", "GetShortPathNameW");
   Require_Binding ("src/platform/windows/hostkit-native.adb", "AssocQueryStringW");
   Require_Win32_Call ("src/platform/windows/hostkit-errors.adb", "GetLastError", "Get_Last_Error");
   Require_Win32_Call ("src/platform/windows/hostkit-fs.adb", "GetFileType", "Get_File_Type");
   Require_Binding ("src/platform/windows/hostkit-fs.adb", "SHGetKnownFolderPath");
   Require_Binding ("src/platform/windows/hostkit-native.adb", "SetInformationJobObject");
   Require_Binding
     ("src/platform/windows/hostkit-metadata.adb", "ConvertSecurityDescriptorToStringSecurityDescriptorW");
   Require_Binding
     ("src/platform/windows/hostkit-metadata.adb", "ConvertStringSecurityDescriptorToSecurityDescriptorW");
   Require_Binding ("src/platform/windows/hostkit-metadata.adb", "EqualSid");
   Require_Win32_Call
     ("src/platform/windows/hostkit-metadata_copy.adb", "GetVolumeInformationByHandleW",
      "Get_Volume_Information_By_Handle");
   --  Whether a volume keeps ACLs is one answer, Hostkit.Win32's, which
   --  Private_Paths and Private_To_Current_User share: what the one makes
   --  private on a FAT volume, the other calls private.
   Require_Win32_Call
     ("src/platform/windows/hostkit-win32.adb", "GetVolumeInformationByHandleW",
      "Get_Volume_Information_By_Handle");
   Require_Text
     ("src/platform/windows/hostkit-private_paths.adb", "Keeps_Access_Control (",
      "src/platform/windows/hostkit-private_paths.adb must ask Hostkit.Win32.Keeps_Access_Control");
   Require_Text
     ("src/platform/windows/hostkit-metadata-private_to_current_user.adb", "Keeps_Access_Control (",
      "src/platform/windows/hostkit-metadata-private_to_current_user.adb must ask Hostkit.Win32.Keeps_Access_Control");
   --  The process token is read one way, Hostkit.Win32.Read_Token's, by
   --  every body that asks who the current user is: three copies of it had
   --  drifted apart in buffer, type and error reporting.
   Require_Text
     ("src/platform/windows/hostkit-private_paths.adb", "Read_Token (",
      "src/platform/windows/hostkit-private_paths.adb must read the token through Hostkit.Win32.Read_Token");
   Require_Text
     ("src/platform/windows/hostkit-private_paths.adb", "Current_User_Sid_Text",
      "src/platform/windows/hostkit-private_paths.adb must read the SID through Hostkit.Win32.Current_User_Sid_Text");
   Require_Text
     ("src/platform/windows/hostkit-metadata-private_to_current_user.adb", "Read_Token (",
      "src/platform/windows/hostkit-metadata-private_to_current_user.adb must read the token through "
      & "Hostkit.Win32.Read_Token");
   --  Linux and macOS apply one owner, mode and link rule, written once in
   --  src/platform/posix; macOS adds only its extended-ACL test.
   Require_Text
     ("src/platform/linux/hostkit-metadata-private_to_current_user.adb", "Private_By_Mode (",
      "src/platform/linux/hostkit-metadata-private_to_current_user.adb must apply Hostkit.Metadata.Private_By_Mode");
   Require_Text
     ("src/platform/macos/hostkit-metadata-private_to_current_user.adb", "Private_By_Mode (",
      "src/platform/macos/hostkit-metadata-private_to_current_user.adb must apply Hostkit.Metadata.Private_By_Mode");
   Require_Binding ("src/platform/macos/hostkit-metadata-private_to_current_user.adb", "acl_get_link_np");
   Require_Binding ("src/platform/macos/hostkit-trash.adb", "objc_msgSend");
   Require_Text
     ("src/platform/macos/hostkit-trash.adb",
      """trashItemAtURL:resultingItemURL:error:""",
      "src/platform/macos/hostkit-trash.adb must send trashItemAtURL:resultingItemURL:error:");

   --  The host's locale. POSIX has none, and answers "" on purpose.
   Require_Binding ("src/platform/windows/hostkit-host.adb", "GetUserDefaultLocaleName");
   Require_Binding ("src/platform/macos/hostkit-host.adb", "CFLocaleCopyCurrent");

   --  uname-style host reporting. POSIX hosts use uname; Windows uses the
   --  native version query rather than environment guesses or shell commands.
   Require_Binding ("src/platform/linux/hostkit-host.adb", "uname");
   Require_Binding ("src/platform/macos/hostkit-host.adb", "uname");
   Require_Binding ("src/platform/windows/hostkit-host.adb", "RtlGetVersion");

   --  Login/session name used by logname-style callers.
   Require_Binding ("src/platform/linux/hostkit-host.adb", "getlogin_r");
   Require_Binding ("src/platform/macos/hostkit-host.adb", "getlogin_r");
   Require_Binding ("src/platform/windows/hostkit-host.adb", "GetUserNameW");

   --  Opening only a regular file, the descriptor itself being asked what it
   --  is, and writing a sparse copy. Moved here from files, which had bound
   --  these itself in per-OS bodies of its own.
   Require_Binding ("src/platform/linux/hostkit-regular_files.adb", "open");
   Require_Binding ("src/platform/linux/hostkit-regular_files.adb", "statx");
   Require_Binding ("src/platform/linux/hostkit-regular_files.adb", "lseek");
   Require_Binding ("src/platform/linux/hostkit-regular_files.adb", "ftruncate");
   Require_Binding ("src/platform/macos/hostkit-regular_files.adb", "open");
   Require_Text
     ("src/platform/macos/hostkit-regular_files.adb",
      "External_Name => Hostkit.Darwin_Symbols.Fstat",
      "src/platform/macos/hostkit-regular_files.adb must bind Darwin_Symbols.Fstat");
   Require_Binding ("src/platform/macos/hostkit-regular_files.adb", "lseek");
   Require_Binding ("src/platform/macos/hostkit-regular_files.adb", "ftruncate");
   Require_Win32_Call ("src/platform/windows/hostkit-regular_files.adb", "CreateFileW", "Create_File");
   Require_Win32_Call
     ("src/platform/windows/hostkit-regular_files.adb", "GetFileInformationByHandle", "Get_File_Information");
   Require_Binding ("src/platform/windows/hostkit-regular_files.adb", "_open_osfhandle");
   Require_Binding ("src/platform/windows/hostkit-regular_files.adb", "DeviceIoControl");
   Require_Binding ("src/platform/windows/hostkit-regular_files.adb", "_lseeki64");
   Require_Binding ("src/platform/windows/hostkit-regular_files.adb", "SetEndOfFile");
   Require_Binding ("src/platform/windows/hostkit-metadata_copy.adb", "FindFirstStreamW");
   Require_Binding ("src/platform/windows/hostkit-metadata_copy.adb", "EncryptFileW");

   --  Lending a directory its owner's write bit for a rename, through a held
   --  descriptor. Windows has no such rule, and its body binds nothing.
   Require_Binding ("src/platform/linux/hostkit-directory_write_access.adb", "open");
   Require_Binding ("src/platform/linux/hostkit-directory_write_access.adb", "statx");
   Require_Binding ("src/platform/linux/hostkit-directory_write_access.adb", "geteuid");
   Require_Binding ("src/platform/linux/hostkit-directory_write_access.adb", "chmod");
   Require_Binding ("src/platform/macos/hostkit-directory_write_access.adb", "open");
   Require_Text
     ("src/platform/macos/hostkit-directory_write_access.adb",
      "External_Name => Hostkit.Darwin_Symbols.Fstat",
      "src/platform/macos/hostkit-directory_write_access.adb must bind Darwin_Symbols.Fstat");
   Require_Binding ("src/platform/macos/hostkit-directory_write_access.adb", "geteuid");
   Require_Binding ("src/platform/macos/hostkit-directory_write_access.adb", "fchmod");

   --  Reading a link's own target, which Windows has no readlink for.
   Require_Binding ("src/platform/linux/hostkit-fs.adb", "readlink");
   Require_Binding ("src/platform/windows/hostkit-fs.adb", "DeviceIoControl");
   --  Long-path file operations: each host opens, creates, lists and asks
   --  the working directory through its own call, not the GNAT runtime.
   Require_Binding ("src/platform/windows/hostkit-regular_files.adb", "_wopen");
   Require_Binding ("src/platform/windows/hostkit-fs.adb", "CreateDirectoryW");
   Require_Binding ("src/platform/windows/hostkit-fs.adb", "GetCurrentDirectoryW");
   Require_Binding ("src/platform/windows/hostkit-fs.adb", "_wfopen");
   Require_Binding ("src/platform/windows/hostkit-fs.adb", "DeleteFileW");
   Require_Win32_Call ("src/platform/windows/hostkit-directory_listing.adb", "FindFirstFileW", "Find_First_File");
   Require_Win32_Call ("src/platform/windows/hostkit-directory_listing.adb", "FindNextFileW", "Find_Next_File");
   --  Linux and macOS share mkdir and getcwd in the Hostkit.Fs subunits of
   --  src/platform/posix.
   Require_Binding ("src/platform/posix/hostkit-fs-create_directory.adb", "mkdir");
   Require_Binding ("src/platform/posix/hostkit-fs-current_directory.adb", "getcwd");
   Require_Binding ("src/platform/linux/hostkit-fs.adb", "fopen");
   Require_Binding ("src/platform/macos/hostkit-fs.adb", "fopen");
   --  Size, modification time and the owner's access at any depth, which
   --  GNAT's Windows runtime refuses past 260 characters.
   Require_Binding ("src/platform/linux/hostkit-fs.adb", "statx");
   Require_Text
     ("src/platform/macos/hostkit-fs.adb",
      "External_Name => Hostkit.Darwin_Symbols.Stat;",
      "src/platform/macos/hostkit-fs.adb must bind Darwin_Symbols.Stat");
   Require_Text
     ("src/platform/macos/hostkit-fs.adb",
      "External_Name => Hostkit.Darwin_Symbols.Lstat;",
      "src/platform/macos/hostkit-fs.adb must bind Darwin_Symbols.Lstat");
   Require_Win32_Call ("src/platform/windows/hostkit-fs.adb", "GetFileAttributesExW", "Get_File_Attributes_Ex");
   Require_Win32_Call ("src/platform/windows/hostkit-fs.adb", "GetFileInformationByHandle", "Get_File_Information");
   Require_Win32_Call ("src/platform/windows/hostkit-fs.adb", "GetSecurityInfo", "Get_Security_Info");
   Require_Binding ("src/platform/windows/hostkit-fs.adb", "DuplicateToken");
   Require_Binding ("src/platform/windows/hostkit-fs.adb", "AccessCheck");
   Require_Win32_Call ("src/platform/windows/hostkit-fs.adb", "GetVolumePathNameW", "Get_Volume_Path_Name");

   Check_Generated_Artifacts;

   Run_Command ("build hostkit library", Root, Build_Command);
   Run_Command ("build hostkit tests", Root & "/tests", Build_Command);
   Run_Command ("run hostkit tests", Root & "/tests", Tests_Run_Command);

   if Errors = 0 then
      Put_Line ("hostkit release check passed");
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Success);
   else
      Put_Line
        (Standard_Error,
         "hostkit release check failed:" & Natural'Image (Errors) & " error(s)");
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
exception
   when Program_Error =>
      null;
end Check_Hostkit;
