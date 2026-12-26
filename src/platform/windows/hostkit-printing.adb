with Ada.Strings.Unbounded;
with Interfaces;
with Interfaces.C;
with Hostkit.Windows_Paths;

--  GDI printing: a WINSPOOL device context with the driver's own DEVMODE, copies and duplex set
--  in it, takes each page as a 32-bit device-independent bitmap.
package body Hostkit.Printing is

   use type Interfaces.C.int;
   use type Interfaces.C.unsigned_long;
   use type Interfaces.C.long;
   use type Interfaces.Unsigned_32;
   use type System.Address;
   use type Ada.Streams.Stream_Element_Offset;

   subtype C_DWord is Interfaces.C.unsigned_long;
   subtype BOOL is Interfaces.C.int;
   subtype Wide_Text is Wide_String;

   function Enum_Printers
     (Flags : C_DWord; Name : System.Address; Level : C_DWord; Buffer : System.Address; Size : C_DWord;
      Needed, Returned : access C_DWord) return BOOL
     with Import, Convention => Stdcall, External_Name => "EnumPrintersW";

   function Get_Default_Printer (Buffer : System.Address; Size : access C_DWord) return BOOL
     with Import, Convention => Stdcall, External_Name => "GetDefaultPrinterW";

   function Open_Printer (Name : System.Address; Printer : access System.Address; Defaults : System.Address)
     return BOOL
     with Import, Convention => Stdcall, External_Name => "OpenPrinterW";

   function Close_Printer (Printer : System.Address) return BOOL
     with Import, Convention => Stdcall, External_Name => "ClosePrinter";

   function Document_Properties
     (Window, Printer, Name, Output, Input : System.Address; Mode : C_DWord) return Interfaces.C.long
     with Import, Convention => Stdcall, External_Name => "DocumentPropertiesW";

   function Create_DC (Driver, Device, Port, Mode : System.Address) return System.Address
     with Import, Convention => Stdcall, External_Name => "CreateDCW";

   function Delete_DC (Context : System.Address) return BOOL
     with Import, Convention => Stdcall, External_Name => "DeleteDC";

   function Start_Doc (Context : System.Address; Info : System.Address) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "StartDocW";

   function End_Doc (Context : System.Address) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "EndDoc";

   function Abort_Doc (Context : System.Address) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "AbortDoc";

   function Start_Page (Context : System.Address) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "StartPage";

   function End_Page (Context : System.Address) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "EndPage";

   function Get_Device_Caps (Context : System.Address; Index : Interfaces.C.int) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "GetDeviceCaps";

   function Set_Stretch_Blt_Mode (Context : System.Address; Mode : Interfaces.C.int) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "SetStretchBltMode";

   function Stretch_DI_Bits
     (Context : System.Address; X, Y, Width, Height, Source_X, Source_Y, Source_Width, Source_Height : Interfaces.C.int;
      Bits, Info : System.Address; Usage : Interfaces.C.unsigned; Operation : C_DWord) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "StretchDIBits";

   Printer_Enum_Local : constant C_DWord := 2;
   Printer_Enum_Connections : constant C_DWord := 4;
   --  PRINTER_INFO_4W: the name pointer, the server pointer, then a DWORD of attributes.
   Info_4_Bytes : constant := 2 * Standard'Address_Size / 8 + 8;
   Dm_Out_Buffer : constant C_DWord := 2;
   Dm_In_Buffer : constant C_DWord := 8;
   --  DEVMODEW: dmFields at byte 72, dmOrientation at 76, dmPaperSize at 78, dmCopies at 86,
   --  dmDuplex at 94.
   Fields_At : constant := 72;
   Orientation_At : constant := 76;
   Paper_At : constant := 78;
   Copies_At : constant := 86;
   Duplex_At : constant := 94;
   Dm_Copies : constant Interfaces.Unsigned_32 := 16#0000_0100#;
   Dm_Duplex : constant Interfaces.Unsigned_32 := 16#0000_1000#;
   Dm_Orientation : constant Interfaces.Unsigned_32 := 16#0000_0001#;
   Dm_Paper_Size : constant Interfaces.Unsigned_32 := 16#0000_0002#;
   Dmdup_Simplex : constant := 1;
   Dmdup_Vertical : constant := 2;
   Dmdup_Horizontal : constant := 3;
   --  DMORIENT_PORTRAIT and DMORIENT_LANDSCAPE.
   Orientation_Code : constant array (Portrait .. Landscape) of Natural := [1, 2];
   --  DMPAPER_A4, DMPAPER_LETTER, DMPAPER_LEGAL, DMPAPER_A3 and DMPAPER_A5.
   Paper_Code : constant array (A4 .. A5) of Natural := [9, 1, 5, 8, 11];
   Horzres : constant := 8;
   Vertres : constant := 10;
   Logpixelsx : constant := 88;
   Logpixelsy : constant := 90;
   Halftone : constant := 4;
   Srccopy : constant C_DWord := 16#00CC_0020#;
   Header_Bytes : constant := 40;

   function Terminated (Text : String) return Wide_Text is
     (Hostkit.Windows_Paths.From_UTF_8 (Text) & Wide_Character'Val (0));

   --  The UTF-8 form of the nul-terminated UTF-16 text at Where.
   function Text_At (Where : System.Address) return String is
      Units : Wide_Text (1 .. 32_767) with Import, Address => Where;
      Last : Natural := 0;
   begin
      if Where = System.Null_Address then
         return "";
      end if;
      while Last < Units'Last and then Units (Last + 1) /= Wide_Character'Val (0) loop
         Last := Last + 1;
      end loop;
      return Hostkit.Windows_Paths.To_UTF_8 (Units (1 .. Last));
   end Text_At;

   function Printers return String_Vectors.Vector is
      Result : String_Vectors.Vector;
      Needed, Count : aliased C_DWord := 0;
      Flags : constant C_DWord := Printer_Enum_Local + Printer_Enum_Connections;
      Ignored : BOOL;
   begin
      Ignored := Enum_Printers (Flags, System.Null_Address, 4, System.Null_Address, 0, Needed'Access, Count'Access);
      if Needed = 0 or else Needed > 16 * 1024 * 1024 then
         return Result;
      end if;
      declare
         Buffer : Ada.Streams.Stream_Element_Array (1 .. Ada.Streams.Stream_Element_Offset (Needed))
           with Alignment => 8;
      begin
         if Enum_Printers (Flags, System.Null_Address, 4, Buffer'Address, Needed, Needed'Access, Count'Access) = 0
         then
            return Result;
         end if;
         for I in 0 .. Natural (Count) - 1 loop
            declare
               At_Entry : constant Ada.Streams.Stream_Element_Offset :=
                 Buffer'First + Ada.Streams.Stream_Element_Offset (I * Info_4_Bytes);
               Name : System.Address
                 with Import, Address => Buffer (At_Entry)'Address;
            begin
               Result.Append (Ada.Strings.Unbounded.To_Unbounded_String (Text_At (Name)));
            end;
         end loop;
      end;
      return Result;
   end Printers;

   function Default_Printer return String is
      Size : aliased C_DWord := 0;
      Ignored : BOOL;
   begin
      Ignored := Get_Default_Printer (System.Null_Address, Size'Access);
      if Size = 0 or else Size > 32_767 then
         return "";
      end if;
      declare
         Units : Wide_Text (1 .. Natural (Size));
      begin
         if Get_Default_Printer (Units'Address, Size'Access) = 0 then
            return "";
         end if;
         return Text_At (Units'Address);
      end;
   end Default_Printer;

   function Is_Open (Item : Job) return Boolean is (Item.Context /= System.Null_Address);

   procedure Put_Half (Bytes : in out Ada.Streams.Stream_Element_Array; At_Byte : Natural; Value : Natural) is
   begin
      Bytes (Bytes'First + Ada.Streams.Stream_Element_Offset (At_Byte)) := Ada.Streams.Stream_Element (Value mod 256);
      Bytes (Bytes'First + Ada.Streams.Stream_Element_Offset (At_Byte + 1)) :=
        Ada.Streams.Stream_Element (Value / 256 mod 256);
   end Put_Half;

   function Start (Printer, Title : String; Settings : Job_Settings; Item : out Job) return Boolean is
      Copies : constant Positive := Settings.Copies;
      Name : aliased Wide_Text := Terminated (Printer);
      Driver : aliased Wide_Text := Terminated ("WINSPOOL");
      Doc_Name : aliased Wide_Text := Terminated (Title);
      Handle : aliased System.Address := System.Null_Address;
      Ignored : BOOL;
      --  DOCINFOW: cbSize, then lpszDocName, lpszOutput, lpszDatatype, then fwType.
      type Doc_Info is record
         Size : Interfaces.C.int;
         Doc_Name, Output, Data_Type : System.Address;
         Kind : C_DWord;
      end record
        with Convention => C;
      Info : aliased Doc_Info := (Doc_Info'Size / 8, Doc_Name'Address, System.Null_Address, System.Null_Address, 0);
   begin
      Item.Context := System.Null_Address;
      if Printer'Length = 0 or else Copies > 999
        or else Open_Printer (Name'Address, Handle'Access, System.Null_Address) = 0
      then
         return False;
      end if;
      declare
         Size : constant Interfaces.C.long :=
           Document_Properties (System.Null_Address, Handle, Name'Address, System.Null_Address, System.Null_Address, 0);
      begin
         if Size in 96 .. 1_048_576 then
            declare
               Mode : Ada.Streams.Stream_Element_Array (1 .. Ada.Streams.Stream_Element_Offset (Size))
                 with Alignment => 8;
               Fields : Interfaces.Unsigned_32 with Import, Address => Mode (Fields_At + 1)'Address;
            begin
               if Document_Properties (System.Null_Address, Handle, Name'Address, Mode'Address, System.Null_Address,
                                       Dm_Out_Buffer) >= 0
               then
                  if (Fields and Dm_Copies) /= 0 then
                     Put_Half (Mode, Copies_At, Copies);
                  end if;
                  if (Fields and Dm_Duplex) /= 0 then
                     Put_Half (Mode, Duplex_At, (case Settings.Sides is
                                                    when One_Sided => Dmdup_Simplex,
                                                    when Long_Edge => Dmdup_Vertical,
                                                    when Short_Edge => Dmdup_Horizontal));
                  end if;
                  if (Fields and Dm_Orientation) /= 0 and then Settings.Orientation /= Printer_Orientation then
                     Put_Half (Mode, Orientation_At, Orientation_Code (Settings.Orientation));
                  end if;
                  if (Fields and Dm_Paper_Size) /= 0 and then Settings.Paper /= Printer_Paper then
                     Put_Half (Mode, Paper_At, Paper_Code (Settings.Paper));
                  end if;
                  --  The driver checks the changed settings against what it can do.
                  if Document_Properties (System.Null_Address, Handle, Name'Address, Mode'Address, Mode'Address,
                                          Dm_In_Buffer + Dm_Out_Buffer) >= 0
                  then
                     Item.Context := Create_DC (Driver'Address, Name'Address, System.Null_Address, Mode'Address);
                  end if;
               end if;
            end;
         end if;
      end;
      Ignored := Close_Printer (Handle);
      if Item.Context = System.Null_Address then
         return False;
      elsif Start_Doc (Item.Context, Info'Address) <= 0 then
         Ignored := Delete_DC (Item.Context);
         Item.Context := System.Null_Address;
         return False;
      end if;
      return True;
   end Start;

   function Start
     (Printer, Title : String; Copies : Positive; Two_Sided : Boolean; Item : out Job) return Boolean
   is (Start (Printer, Title, (Copies => Copies, Sides => (if Two_Sided then Long_Edge else One_Sided), others => <>),
              Item));

   procedure Measure (Item : Job; Width, Height, Dots_X, Dots_Y : out Natural) is
      function Cap (Index : Interfaces.C.int) return Natural is
         Value : constant Interfaces.C.int := Get_Device_Caps (Item.Context, Index);
      begin
         return (if Value > 0 then Natural (Value) else 0);
      end Cap;
   begin
      if Item.Context = System.Null_Address then
         Width := 0;
         Height := 0;
         Dots_X := 0;
         Dots_Y := 0;
         return;
      end if;
      Width := Cap (Horzres);
      Height := Cap (Vertres);
      Dots_X := Cap (Logpixelsx);
      Dots_Y := Cap (Logpixelsy);
   end Measure;

   function Put_Page (Item : Job; Width, Height : Positive; Pixels : Ada.Streams.Stream_Element_Array) return Boolean
   is
      Count : constant Long_Long_Integer := Long_Long_Integer (Width) * Long_Long_Integer (Height);
      Area_W, Area_H, Dots_X, Dots_Y : Natural;
   begin
      if Item.Context = System.Null_Address or else Count > Most_Pixels
        or else Pixels'Length /= Ada.Streams.Stream_Element_Offset (4 * Count)
      then
         return False;
      end if;
      Measure (Item, Area_W, Area_H, Dots_X, Dots_Y);
      if Area_W = 0 or else Area_H = 0 then
         return False;
      end if;
      declare
         --  The rows top down as blue, green, red and an unused byte; a negative height says top down.
         Bits : Ada.Streams.Stream_Element_Array (1 .. Ada.Streams.Stream_Element_Offset (4 * Count));
         Header : Ada.Streams.Stream_Element_Array (1 .. Header_Bytes) := [others => 0];
         procedure Word (At_Byte : Ada.Streams.Stream_Element_Offset; Value : Interfaces.Unsigned_32; Size : Positive)
         is
         begin
            for I in 0 .. Size - 1 loop
               Header (At_Byte + Ada.Streams.Stream_Element_Offset (I)) :=
                 Ada.Streams.Stream_Element (Interfaces.Shift_Right (Value, 8 * I) and 16#FF#);
            end loop;
         end Word;
         Scale : constant Long_Float :=
           Long_Float'Min (Long_Float (Area_W) / Long_Float (Width), Long_Float (Area_H) / Long_Float (Height));
         Shown_W : constant Natural := Natural (Long_Float (Width) * Scale);
         Shown_H : constant Natural := Natural (Long_Float (Height) * Scale);
         Source : Ada.Streams.Stream_Element_Offset := Pixels'First;
         Ok : Boolean;
         Ignored : Interfaces.C.int;
      begin
         for Target in 0 .. Ada.Streams.Stream_Element_Offset (Count) - 1 loop
            Bits (4 * Target + 1) := Pixels (Source + 2);
            Bits (4 * Target + 2) := Pixels (Source + 1);
            Bits (4 * Target + 3) := Pixels (Source);
            Bits (4 * Target + 4) := 0;
            Source := Source + 4;
         end loop;
         Word (1, Header_Bytes, 4);
         Word (5, Interfaces.Unsigned_32 (Width), 4);
         Word (9, Interfaces.Unsigned_32'Last - Interfaces.Unsigned_32 (Height) + 1, 4);
         Word (13, 1, 2);
         Word (15, 32, 2);
         if Start_Page (Item.Context) <= 0 then
            return False;
         end if;
         Ignored := Set_Stretch_Blt_Mode (Item.Context, Halftone);
         Ok := Stretch_DI_Bits
           (Item.Context, Interfaces.C.int ((Area_W - Shown_W) / 2), Interfaces.C.int ((Area_H - Shown_H) / 2),
            Interfaces.C.int (Shown_W), Interfaces.C.int (Shown_H), 0, 0, Interfaces.C.int (Width),
            Interfaces.C.int (Height), Bits'Address, Header'Address, 0, Srccopy) > 0;
         return End_Page (Item.Context) > 0 and then Ok;
      end;
   end Put_Page;

   function Finish (Item : in out Job) return Boolean is
      Done : Boolean;
      Ignored : BOOL;
   begin
      if Item.Context = System.Null_Address then
         return False;
      end if;
      Done := End_Doc (Item.Context) > 0;
      Ignored := Delete_DC (Item.Context);
      Item.Context := System.Null_Address;
      return Done;
   end Finish;

   procedure Cancel (Item : in out Job) is
      Ignored : Interfaces.C.int;
      Ignored_Deleted : BOOL;
   begin
      if Item.Context /= System.Null_Address then
         Ignored := Abort_Doc (Item.Context);
         Ignored_Deleted := Delete_DC (Item.Context);
         Item.Context := System.Null_Address;
      end if;
   end Cancel;

end Hostkit.Printing;
