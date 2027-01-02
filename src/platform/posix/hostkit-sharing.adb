with Ada.Strings.Unbounded;
with Hostkit.Desktop_Commands;
with Hostkit.Host;
with Hostkit.Process;

package body Hostkit.Sharing is

   use type Hostkit.Host.Kind;

   Is_Mac : constant Boolean := Hostkit.Host.Current = Hostkit.Host.MacOS;

   function Start (Command : String_Vectors.Vector) return Boolean is
      Arguments : String_Vectors.Vector := Command;
   begin
      Arguments.Delete_First;
      return Hostkit.Process.Launch (Ada.Strings.Unbounded.To_String (Command.First_Element), Arguments);
   end Start;

   function Can_Mail return Boolean is
     (Hostkit.Process.Is_Runnable (if Is_Mac then "open" else "xdg-email"));

   function Mail (Paths : String_Vectors.Vector) return Boolean is
     (not Paths.Is_Empty and then Can_Mail
      and then Start
                 (if Is_Mac then Hostkit.Desktop_Commands.Mac_Open ("com.apple.mail", Paths)
                  else Hostkit.Desktop_Commands.Mail (Paths)));

   function Is_There (Program : Hostkit.Desktop_Commands.Bluetooth_Program) return Boolean is
     (Hostkit.Process.Is_Runnable
        (Ada.Strings.Unbounded.To_String
           (Hostkit.Desktop_Commands.Bluetooth (Program, String_Vectors.Empty_Vector).First_Element)));

   function Can_Send_By_Bluetooth return Boolean is
     (if Is_Mac then Hostkit.Process.Is_Runnable ("open")
      else (for some Program in Hostkit.Desktop_Commands.Bluetooth_Program => Is_There (Program)));

   function Send_By_Bluetooth (Paths : String_Vectors.Vector) return Boolean is
   begin
      if Paths.Is_Empty then
         return False;
      elsif Is_Mac then
         return Start (Hostkit.Desktop_Commands.Mac_Open ("com.apple.BluetoothFileExchange", Paths));
      end if;
      for Program in Hostkit.Desktop_Commands.Bluetooth_Program loop
         if Is_There (Program) then
            return Start (Hostkit.Desktop_Commands.Bluetooth (Program, Paths));
         end if;
      end loop;
      return False;
   end Send_By_Bluetooth;

end Hostkit.Sharing;
