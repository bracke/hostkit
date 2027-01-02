with Ada.Strings.Unbounded;
with Hostkit.Desktop_Commands;
with Hostkit.Host;
with Hostkit.Process;

package body Hostkit.Desktop_Background is

   use type Hostkit.Host.Kind;

   function Commands (Picture : String) return Hostkit.Desktop_Commands.Command_List is
      Desktop : UString;
   begin
      return
        (if Hostkit.Host.Current = Hostkit.Host.MacOS then Hostkit.Desktop_Commands.Mac_Background (Picture)
         elsif Hostkit.Process.Environment_Value ("XDG_CURRENT_DESKTOP", Desktop)
         then Hostkit.Desktop_Commands.Background (Ada.Strings.Unbounded.To_String (Desktop), Picture)
         else Hostkit.Desktop_Commands.Background ("", Picture));
   end Commands;

   function Is_Supported return Boolean is
      List : constant Hostkit.Desktop_Commands.Command_List := Commands ("/");
   begin
      return List'Length > 0
        and then Hostkit.Process.Is_Runnable
                   (Ada.Strings.Unbounded.To_String (List (List'First).First_Element));
   end Is_Supported;

   function Set (Picture : String) return Boolean is
      List : constant Hostkit.Desktop_Commands.Command_List := Commands (Picture);
   begin
      for Command of List loop
         declare
            Arguments : String_Vectors.Vector := Command;
            Outcome   : Hostkit.Process.Process_Outcome;
         begin
            Arguments.Delete_First;
            Outcome := Hostkit.Process.Run_Captured
              (Ada.Strings.Unbounded.To_String (Command.First_Element), Arguments,
               Stdin_Path => "/dev/null", Stdout_Path => "/dev/null", Stderr_Path => "/dev/null",
               Timeout_Ms => 10_000);
            if not Outcome.Started or else Outcome.Timed_Out or else Outcome.Exit_Status /= 0 then
               return False;
            end if;
         end;
      end loop;
      return List'Length > 0;
   end Set;

end Hostkit.Desktop_Background;
