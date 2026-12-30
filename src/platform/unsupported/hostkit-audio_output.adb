--  A host this crate has no body for: nothing played. Every Open answers Unsupported -- a refusal,
--  not a guess -- and a Write on a device never opened answers Failed.
package body Hostkit.Audio_Output is

   use Ada.Strings.Unbounded;

   --  The current backend supports only the system default.
   --  No output routing API on this host.
   function Default_Device return String is ("");

   function Devices return String_Vectors.Vector is (String_Vectors.Empty_Vector);

   function Is_Supported return Boolean is (False);

   procedure Open
     (Item     : in out Device;
      Rate     : Sample_Rate;
      Channels : Channel_Count;
      Name     : String;
      Result   : out Outcome;
      Reason   : out Unbounded_String;
      Device_Id : String := "")
   is
      pragma Unreferenced (Rate, Channels, Name, Device_Id);
   begin
      Item.Stream := System.Null_Address;
      Result := Unsupported;
      Reason := To_Unbounded_String ("this host is not one hostkit plays sound on");
   end Open;

   procedure Write
     (Item   : in out Device;
      Data   : Ada.Streams.Stream_Element_Array;
      Result : out Outcome;
      Reason : out Unbounded_String)
   is
      pragma Unreferenced (Item, Data);
   begin
      Result := Failed;
      Reason := To_Unbounded_String ("not open");
   end Write;

   function Played (Item : Device) return Frame_Count is (0);

   function Written (Item : Device) return Frame_Count is (0);

   procedure Flush (Item : in out Device) is
   begin
      Item.Stream := System.Null_Address;
   end Flush;

   procedure Drain (Item : in out Device; Result : out Outcome) is
      pragma Unreferenced (Item);
   begin
      Result := Failed;
   end Drain;

   procedure Close (Item : in out Device) is
   begin
      Item.Stream := System.Null_Address;
   end Close;

   function Is_Open (Item : Device) return Boolean is (False);

end Hostkit.Audio_Output;
