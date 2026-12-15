with Ada.Unchecked_Conversion;
with Ada.Unchecked_Deallocation;
with Hostkit.Windows_Paths;
with Interfaces.C;
with System;
with System.Address_To_Access_Conversions;
with System.Storage_Elements;

--  The shell's IShellItemImageFactory, asked for an item's icon only
--  (SIIGBF_ICONONLY: never a thumbnail of what a file holds), then the
--  bitmap it hands back read through GetDIBits as 32-bit rows from the top.
--  The shell's bitmap carries premultiplied alpha; an icon with none at all
--  (every alpha 0, an old icon with only a mask) is taken as opaque.
package body Hostkit.Shell_Icons is

   use type Interfaces.C.int;
   use type Interfaces.C.unsigned_long;
   use type Interfaces.Integer_32;
   use type Interfaces.Unsigned_8;
   use type Interfaces.Unsigned_32;
   use type Interfaces.Unsigned_64;
   use type System.Address;

   type HRESULT is new Interfaces.Unsigned_32;

   S_OK    : constant HRESULT := 0;
   S_False : constant HRESULT := 1;

   function Failed (Result : HRESULT) return Boolean is ((Result and 16#8000_0000#) /= 0);

   type GUID_Tail is array (1 .. 8) of Interfaces.Unsigned_8
     with Convention => C;

   type GUID is record
      Data_1 : Interfaces.Unsigned_32;
      Data_2 : Interfaces.Unsigned_16;
      Data_3 : Interfaces.Unsigned_16;
      Data_4 : GUID_Tail;
   end record
     with Convention => C;

   --  {BCC18B79-BA16-442F-80C4-8A59C30C463B}
   IID_Shell_Item_Image_Factory : aliased constant GUID :=
     (16#BCC1_8B79#, 16#BA16#, 16#442F#, [16#80#, 16#C4#, 16#8A#, 16#59#, 16#C3#, 16#0C#, 16#46#, 16#3B#]);

   function Co_Initialize_Ex (Reserved : System.Address; Model : Interfaces.C.unsigned_long) return HRESULT
     with Import, Convention => Stdcall, External_Name => "CoInitializeEx";

   procedure Co_Uninitialize
     with Import, Convention => Stdcall, External_Name => "CoUninitialize";

   function SH_Create_Item_From_Parsing_Name
     (Path         : System.Address;
      Bind_Context : System.Address;
      Iid          : access constant GUID;
      Item         : access System.Address)
      return HRESULT
     with Import, Convention => Stdcall, External_Name => "SHCreateItemFromParsingName";

   Coinit_Apartment_Threaded : constant := 16#2#;
   Coinit_Disable_Ole1dde    : constant := 16#4#;

   --  SIIGBF_ICONONLY.
   Icon_Only : constant Interfaces.C.int := 16#4#;

   --  BITMAP, as GetObjectW fills it.
   type Bitmap_Description is record
      Kind         : Interfaces.Integer_32;
      Width        : Interfaces.Integer_32;
      Height       : Interfaces.Integer_32;
      Width_Bytes  : Interfaces.Integer_32;
      Planes       : Interfaces.Unsigned_16;
      Bits_Pixel   : Interfaces.Unsigned_16;
      Bits         : System.Address;
   end record
     with Convention => C;

   --  BITMAPINFOHEADER, with room for the colour table GetDIBits may write.
   type Colour_Table is array (1 .. 4) of Interfaces.Unsigned_32
     with Convention => C;

   type Bitmap_Info is record
      Header_Size      : Interfaces.Unsigned_32 := 40;
      Width            : Interfaces.Integer_32 := 0;
      Height           : Interfaces.Integer_32 := 0;
      Planes           : Interfaces.Unsigned_16 := 1;
      Bit_Count        : Interfaces.Unsigned_16 := 32;
      Compression      : Interfaces.Unsigned_32 := 0;
      Size_Image       : Interfaces.Unsigned_32 := 0;
      X_Pels_Per_Meter : Interfaces.Integer_32 := 0;
      Y_Pels_Per_Meter : Interfaces.Integer_32 := 0;
      Colours_Used     : Interfaces.Unsigned_32 := 0;
      Colours_Wanted   : Interfaces.Unsigned_32 := 0;
      Colours          : Colour_Table := [others => 0];
   end record
     with Convention => C;

   function Get_DC (Window : System.Address) return System.Address
     with Import, Convention => Stdcall, External_Name => "GetDC";

   function Release_DC (Window, DC : System.Address) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "ReleaseDC";

   function Get_Object (Object : System.Address; Count : Interfaces.C.int; Buffer : System.Address)
     return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "GetObjectW";

   function Get_DI_Bits
     (DC     : System.Address;
      Bitmap : System.Address;
      Start  : Interfaces.C.unsigned;
      Lines  : Interfaces.C.unsigned;
      Bits   : System.Address;
      Info   : System.Address;
      Usage  : Interfaces.C.unsigned)
      return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "GetDIBits";

   function Delete_Object (Object : System.Address) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "DeleteObject";

   --  A vtable slot of a COM object: its first word points at the table.
   package Address_Cells is new System.Address_To_Access_Conversions (System.Address);

   function Slot (Object : System.Address; Index : Natural) return System.Address is
      Table : constant System.Address := Address_Cells.To_Pointer (Object).all;
   begin
      return Address_Cells.To_Pointer
        (System.Storage_Elements."+"
           (Table, System.Storage_Elements.Storage_Offset (Index * (System.Address'Size / 8)))).all;
   end Slot;

   --  IUnknown::Release = 2; IShellItemImageFactory::GetImage = 3, whose SIZE
   --  (two LONGs) travels by value in one 64-bit register.
   type Release_Method is access function (This : System.Address) return Interfaces.Unsigned_32
     with Convention => Stdcall;
   type Get_Image_Method is access function
     (This   : System.Address;
      Size   : Interfaces.Unsigned_64;
      Flags  : Interfaces.C.int;
      Bitmap : access System.Address)
      return HRESULT
     with Convention => Stdcall;

   function To_Release is new Ada.Unchecked_Conversion (System.Address, Release_Method);
   function To_Get_Image is new Ada.Unchecked_Conversion (System.Address, Get_Image_Method);

   Release_Slot   : constant := 2;
   Get_Image_Slot : constant := 3;

   type Byte_Array is array (Natural range <>) of Interfaces.Unsigned_8
     with Convention => C;
   type Byte_Array_Access is access Byte_Array;
   procedure Free is new Ada.Unchecked_Deallocation (Byte_Array, Byte_Array_Access);

   --  The largest side asked of the shell: its biggest icons are 256.
   Largest : constant := 256;

   function Supported return Boolean is (True);

   --  Bitmap's pixels as RGBA with straight alpha.
   procedure Read_Bitmap
     (Bitmap : System.Address;
      Width  : out Natural;
      Height : out Natural;
      Rgba   : out Byte_Vectors.Vector)
   is
      Description : aliased Bitmap_Description;
      Info        : aliased Bitmap_Info;
      DC          : System.Address;
      Bits        : Byte_Array_Access;
      Lines       : Interfaces.C.int;
      Ignored     : Interfaces.C.int;
   begin
      Width := 0;
      Height := 0;
      Rgba.Clear;
      if Get_Object (Bitmap, Description'Size / 8, Description'Address) = 0
        or else Description.Width <= 0 or else Description.Height = 0
        or else Description.Width > Largest or else abs Description.Height > Largest
      then
         return;
      end if;
      declare
         W : constant Natural := Natural (Description.Width);
         H : constant Natural := Natural (abs Description.Height);
         Any_Alpha : Boolean := False;
      begin
         Info.Width := Interfaces.Integer_32 (W);
         --  Negative: rows from the top, whichever way the bitmap keeps them.
         Info.Height := -Interfaces.Integer_32 (H);
         Bits := new Byte_Array (0 .. 4 * W * H - 1);
         DC := Get_DC (System.Null_Address);
         if DC = System.Null_Address then
            Free (Bits);
            return;
         end if;
         Lines := Get_DI_Bits (DC, Bitmap, 0, Interfaces.C.unsigned (H), Bits.all'Address, Info'Address, 0);
         Ignored := Release_DC (System.Null_Address, DC);
         if Lines /= Interfaces.C.int (H) then
            Free (Bits);
            return;
         end if;
         for I in 0 .. W * H - 1 loop
            if Bits (4 * I + 3) /= 0 then
               Any_Alpha := True;
               exit;
            end if;
         end loop;
         Rgba.Set_Length (Ada.Containers.Count_Type (4 * W * H));
         for I in 0 .. W * H - 1 loop
            declare
               A : constant Interfaces.Unsigned_8 := (if Any_Alpha then Bits (4 * I + 3) else 255);

               --  A premultiplied channel made straight again.
               function Straight (C : Interfaces.Unsigned_8) return Interfaces.Unsigned_8 is
                 (if A = 0 then 0
                  elsif A = 255 then C
                  else Interfaces.Unsigned_8
                         (Natural'Min (255, (Natural (C) * 255 + Natural (A) / 2) / Natural (A))));
            begin
               Rgba.Replace_Element (4 * I, Straight (Bits (4 * I + 2)));
               Rgba.Replace_Element (4 * I + 1, Straight (Bits (4 * I + 1)));
               Rgba.Replace_Element (4 * I + 2, Straight (Bits (4 * I)));
               Rgba.Replace_Element (4 * I + 3, A);
            end;
         end loop;
         Width := W;
         Height := H;
         Free (Bits);
      end;
   exception
      when others =>
         Free (Bits);
         Width := 0;
         Height := 0;
         Rgba.Clear;
   end Read_Bitmap;

   procedure Icon_Of
     (Path   : String;
      Size   : Positive;
      Width  : out Natural;
      Height : out Natural;
      Rgba   : out Byte_Vectors.Vector)
   is
      Side    : constant Interfaces.Unsigned_64 := Interfaces.Unsigned_64 (Positive'Min (Size, Largest));
      Opened  : constant HRESULT :=
        Co_Initialize_Ex (System.Null_Address, Coinit_Apartment_Threaded + Coinit_Disable_Ole1dde);
      --  The shell parses the path as a user would type it: no \\?\ form.
      Name    : aliased Wide_String := Hostkit.Windows_Paths.From_UTF_8 (Path) & Wide_Character'Val (0);
      Factory : aliased System.Address := System.Null_Address;
      Bitmap  : aliased System.Address := System.Null_Address;
      Ignored_Count : Interfaces.Unsigned_32;
      Ignored : Interfaces.C.int;
   begin
      Width := 0;
      Height := 0;
      Rgba.Clear;
      if not Failed
          (SH_Create_Item_From_Parsing_Name
             (Name'Address, System.Null_Address, IID_Shell_Item_Image_Factory'Access, Factory'Access))
        and then Factory /= System.Null_Address
      then
         if not Failed
             (To_Get_Image (Slot (Factory, Get_Image_Slot))
                (Factory, Side + Side * 2**32, Icon_Only, Bitmap'Access))
           and then Bitmap /= System.Null_Address
         then
            Read_Bitmap (Bitmap, Width, Height, Rgba);
            Ignored := Delete_Object (Bitmap);
         end if;
         Ignored_Count := To_Release (Slot (Factory, Release_Slot)) (Factory);
      end if;
      --  S_FALSE: already a single-threaded apartment, still ours to balance.
      if Opened = S_OK or else Opened = S_False then
         Co_Uninitialize;
      end if;
   exception
      when others =>
         Width := 0;
         Height := 0;
         Rgba.Clear;
         if Opened = S_OK or else Opened = S_False then
            Co_Uninitialize;
         end if;
   end Icon_Of;

end Hostkit.Shell_Icons;
