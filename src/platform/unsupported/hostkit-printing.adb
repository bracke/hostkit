--  This host prints through programs a caller starts (CUPS's lp), not a service bound here.
package body Hostkit.Printing is

   use type System.Address;

   function Printers return String_Vectors.Vector is (String_Vectors.Empty_Vector);

   function Default_Printer return String is ("");

   function Is_Open (Item : Job) return Boolean is (Item.Context /= System.Null_Address);

   function Start (Printer, Title : String; Settings : Job_Settings; Item : out Job) return Boolean is
      pragma Unreferenced (Printer, Title, Settings);
   begin
      Item.Context := System.Null_Address;
      return False;
   end Start;

   function Start
     (Printer, Title : String; Copies : Positive; Two_Sided : Boolean; Item : out Job) return Boolean
   is
      pragma Unreferenced (Printer, Title, Copies, Two_Sided);
   begin
      Item.Context := System.Null_Address;
      return False;
   end Start;

   procedure Measure (Item : Job; Width, Height, Dots_X, Dots_Y : out Natural) is
      pragma Unreferenced (Item);
   begin
      Width := 0;
      Height := 0;
      Dots_X := 0;
      Dots_Y := 0;
   end Measure;

   function Put_Page (Item : Job; Width, Height : Positive; Pixels : Ada.Streams.Stream_Element_Array) return Boolean
   is
      pragma Unreferenced (Item, Width, Height, Pixels);
   begin
      return False;
   end Put_Page;

   function Finish (Item : in out Job) return Boolean is
   begin
      Item.Context := System.Null_Address;
      return False;
   end Finish;

   procedure Cancel (Item : in out Job) is
   begin
      Item.Context := System.Null_Address;
   end Cancel;

end Hostkit.Printing;
