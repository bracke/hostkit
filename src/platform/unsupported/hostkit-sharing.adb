package body Hostkit.Sharing is

   --  No known way to ask this host.
   function Can_Mail return Boolean is (False);

   function Mail (Paths : String_Vectors.Vector) return Boolean is
      pragma Unreferenced (Paths);
   begin
      return False;
   end Mail;

   function Can_Send_By_Bluetooth return Boolean is (False);

   function Send_By_Bluetooth (Paths : String_Vectors.Vector) return Boolean is
      pragma Unreferenced (Paths);
   begin
      return False;
   end Send_By_Bluetooth;

end Hostkit.Sharing;
