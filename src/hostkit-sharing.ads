--  Handing files to the program the user sends things with.
package Hostkit.Sharing is

   --  Whether Mail can work here.
   --
   --  Linux: xdg-email is installed. macOS: open is there. Windows: mapi32.dll has
   --  MAPISendMailW (Windows 8 and later). Elsewhere: False.
   --
   --  @return True when sending by e-mail is worth offering.
   function Can_Mail return Boolean;

   --  Open a new message with files attached in the user's e-mail program.
   --
   --  Linux: xdg-email --attach. macOS: open -b com.apple.mail. Both return once the program
   --  has the files. Windows: MAPISendMailW with its dialog, which returns only when the user
   --  has sent or closed the message: call it where waiting holds nothing up.
   --
   --  @param Paths The files' absolute paths; folders cannot be attached.
   --  @return True when the program took them.
   function Mail (Paths : String_Vectors.Vector) return Boolean;

   --  Whether Bluetooth can work here.
   --
   --  Linux: one of the programs Desktop_Commands.Bluetooth_Program looks for is installed.
   --  macOS: open is there. Windows: False, as its wizard takes no files from a caller.
   --
   --  @return True when sending by Bluetooth is worth offering.
   function Can_Send_By_Bluetooth return Boolean;

   --  Open the desktop's Bluetooth window to send files, where the user picks the device.
   --
   --  Linux: bluedevil-sendfile, bluetooth-sendto or blueman-sendto. macOS: Bluetooth File
   --  Exchange. Elsewhere: False.
   --
   --  @param Paths The files' absolute paths.
   --  @return True when the program was started.
   function Send_By_Bluetooth (Paths : String_Vectors.Vector) return Boolean;

end Hostkit.Sharing;
