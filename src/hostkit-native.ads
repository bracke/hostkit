--  The parts of starting a program that only the host can answer. One body per OS;
--  everything above this is portable and shared.
with Hostkit.Metadata;
with Hostkit.Process;

private package Hostkit.Native is

   --  Remember a child started detached (Hostkit.Process.Launch, Open_Native), so that
   --  Reap_Finished_Children collects it once it has finished.
   --
   --  A no-op on Windows, which leaves nothing behind to collect.
   procedure Note_Child (Process_Id : Integer);

   --  Collect the noted children that have already finished, and return at once
   --  whether or not there are any. It must never wait for one that is still running
   --  -- see the note on exiting in Hostkit.Process -- and never touches a child it
   --  was not told about: Hostkit.Spawn and Run_Captured wait for their own, and
   --  collecting one of those would lose its exit status.
   --
   --  A no-op on Windows, which leaves nothing behind to collect.
   procedure Reap_Finished_Children;

   --  Can this host run a *raw* command line -- the exact string a shell parses --
   --  rather than an argument vector?
   --
   --  True only on Windows, and only because there it is the sole way to get a command
   --  line to cmd intact: the C runtime rebuilds a command line from the vector,
   --  re-quoting each argument and escaping the quotes we put there, and cmd then
   --  strips the first and last quote it finds. The line is mangled twice before cmd
   --  ever parses it, and no quoting on our side survives the round trip.
   function Supports_Raw_Command_Line return Boolean;

   --  Run Command verbatim as a process command line. Only meaningful where
   --  Supports_Raw_Command_Line.
   function Run_Command_Line
     (Command     : String;
      Wait        : Boolean;
      Exit_Status : out Integer)
      return Boolean;

   --  Run a program to completion with its output captured, under a deadline. See
   --  Hostkit.Process.Run_Captured, which is the documented face of this.
   function Run_Captured
     (Program           : String;
      Arguments         : String_Vectors.Vector;
      Working_Directory : String;
      Stdin_Path        : String;
      Stdout_Path       : String;
      Stderr_Path       : String;
      Timeout_Ms        : Natural;
      Cancelled         : Hostkit.Process.Cancel_Check;
      Poll              : Hostkit.Process.Poll_Hook;
      Started_Notice    : Hostkit.Process.Started_Hook;
      Whole_Group       : Boolean := False;
      Clean_Wrapper     : Boolean := False;
      Empty_Environment : Boolean := False)
      return Hostkit.Process.Process_Outcome;

   --  Ask a process, by id, to stop. See Hostkit.Process.Request_Stop.
   --  Replace this process's image with a program. See Hostkit.Process.Become,
   --  which is the documented face of this. Returns only on failure.
   function Become_Program
     (Program   : String;
      Arguments : String_Vectors.Vector)
      return Boolean;

   function Request_Stop (Process_Id : Integer) return Boolean;

   --  Whether a process, by id, is still there. See Hostkit.Process.Presence_Of.
   function Presence_Of (Process_Id : Integer) return Hostkit.Process.Presence;

   --  Wait for a descriptor to be ready. See Hostkit.Process.Wait_FD.
   function Wait_FD
     (FD         : Integer;
      For_Write  : Boolean;
      Timeout_MS : Integer)
      return Hostkit.Process.Wait_Outcome;

   --  Which body this is.
   function Native_Backend_Label return String;

   --  The host process user id, when the host has a uid-style identity.
   function Current_User_Id (User_Id : out Hostkit.Metadata.Account_Id) return Boolean;

   --  The host process primary group id, when the host has a gid-style identity.
   function Current_Group_Id (Group_Id : out Hostkit.Metadata.Account_Id) return Boolean;

   --  The host process supplementary group ids, when the host exposes them.
   function Current_Supplementary_Group_Ids
     (Groups : out Hostkit.Process.Group_Id_List;
      Last   : out Natural)
      return Boolean;

   function User_Group_Ids
     (User_Name : String;
      Groups    : out Hostkit.Process.Group_Id_List;
      Last      : out Natural)
      return Boolean;

   --  Start whatever the host thinks Path is, the way a double-click would.
   --  See Hostkit.Process.Open_Native_Outcome.
   function Open_Native (Path : String) return Hostkit.Process.Open_Outcome;

end Hostkit.Native;
