with Interfaces;
with Interfaces.C;
with System;
with System.Storage_Elements;
with Hostkit.Windows_Paths;

--  CF_DIB and "PNG" through user32's clipboard. The clipboard is opened on a message-only
--  window of the calling thread, made for the call: SetClipboardData needs an owner, and an
--  owner destroyed afterwards leaves the data in place, since none of it is delayed.
package body Hostkit.Image_Clipboard is

   use type Interfaces.Unsigned_32;
   use type Interfaces.C.int;
   use type Interfaces.C.unsigned;
   use type System.Address;
   use type System.Storage_Elements.Integer_Address;

   subtype C_DWord is Interfaces.C.unsigned_long;
   subtype C_UInt is Interfaces.C.unsigned;
   subtype BOOL is Interfaces.C.int;

   function Create_Window_Ex
     (Ex_Style : C_DWord; Class_Name, Window_Name : System.Address; Style : C_DWord;
      X, Y, Width, Height : Interfaces.C.int; Parent, Menu, Instance, Param : System.Address)
      return System.Address
     with Import, Convention => Stdcall, External_Name => "CreateWindowExW";

   function Destroy_Window (Window : System.Address) return BOOL
     with Import, Convention => Stdcall, External_Name => "DestroyWindow";

   function Open_Clipboard (Owner : System.Address) return BOOL
     with Import, Convention => Stdcall, External_Name => "OpenClipboard";

   function Empty_Clipboard return BOOL
     with Import, Convention => Stdcall, External_Name => "EmptyClipboard";

   function Close_Clipboard return BOOL
     with Import, Convention => Stdcall, External_Name => "CloseClipboard";

   function Set_Clipboard_Data (Format : C_UInt; Memory : System.Address) return System.Address
     with Import, Convention => Stdcall, External_Name => "SetClipboardData";

   function Register_Clipboard_Format (Name : System.Address) return C_UInt
     with Import, Convention => Stdcall, External_Name => "RegisterClipboardFormatW";

   function Global_Alloc (Flags : C_UInt; Bytes : Interfaces.C.size_t) return System.Address
     with Import, Convention => Stdcall, External_Name => "GlobalAlloc";

   function Global_Lock (Memory : System.Address) return System.Address
     with Import, Convention => Stdcall, External_Name => "GlobalLock";

   function Global_Unlock (Memory : System.Address) return BOOL
     with Import, Convention => Stdcall, External_Name => "GlobalUnlock";

   function Global_Free (Memory : System.Address) return System.Address
     with Import, Convention => Stdcall, External_Name => "GlobalFree";

   procedure Sleep (Milliseconds : C_DWord)
     with Import, Convention => Stdcall, External_Name => "Sleep";

   --  HWND_MESSAGE, (HWND) -3: a window that only receives messages.
   Message_Only : constant System.Address :=
     System.Storage_Elements.To_Address (System.Storage_Elements.Integer_Address'Last - 2);

   Gmem_Moveable : constant C_UInt := 16#0002#;
   Cf_Dib : constant C_UInt := 8;
   Header_Bytes : constant := 40;

   --  Moveable global memory holding Count bytes that Fill writes, or null.
   function Filled
     (Count : Interfaces.C.size_t;
      Fill : not null access procedure (Into : System.Address))
      return System.Address
   is
      Memory : constant System.Address := Global_Alloc (Gmem_Moveable, Count);
      Into : System.Address;
      Ignored : BOOL;
      Ignored_Memory : System.Address;
   begin
      if Memory = System.Null_Address then
         return System.Null_Address;
      end if;
      Into := Global_Lock (Memory);
      if Into = System.Null_Address then
         Ignored_Memory := Global_Free (Memory);
         return System.Null_Address;
      end if;
      Fill (Into);
      Ignored := Global_Unlock (Memory);
      return Memory;
   end Filled;

   --  Hand Memory to the clipboard as Format; the clipboard owns it only on success.
   function Handed (Format : C_UInt; Memory : System.Address) return Boolean is
      Ignored_Memory : System.Address;
   begin
      if Memory = System.Null_Address then
         return False;
      elsif Set_Clipboard_Data (Format, Memory) /= System.Null_Address then
         return True;
      end if;
      Ignored_Memory := Global_Free (Memory);
      return False;
   end Handed;

   function Put (Width, Height : Positive; Pixels, Png : Ada.Streams.Stream_Element_Array) return Boolean is
      use type Ada.Streams.Stream_Element_Offset;
      Count : constant Long_Long_Integer := Long_Long_Integer (Width) * Long_Long_Integer (Height);
      Class : aliased Wide_String := "STATIC" & Wide_Character'Val (0);
      Png_Name : aliased Wide_String := Hostkit.Windows_Paths.From_UTF_8 ("PNG") & Wide_Character'Val (0);
      Window : System.Address;
      Opened : Boolean := False;
      Done : Boolean := False;
      Ignored : BOOL;

      --  BITMAPINFOHEADER, then the rows bottom up as blue, green, red, alpha.
      procedure Put_Bitmap (Into : System.Address) is
         Bytes : Ada.Streams.Stream_Element_Array (1 .. Ada.Streams.Stream_Element_Offset (Header_Bytes + 4 * Count))
           with Import, Address => Into;
         procedure Word (At_Byte : Ada.Streams.Stream_Element_Offset; Value : Interfaces.Unsigned_32;
                         Size : Positive) is
         begin
            for I in 0 .. Size - 1 loop
               Bytes (At_Byte + Ada.Streams.Stream_Element_Offset (I)) :=
                 Ada.Streams.Stream_Element (Interfaces.Shift_Right (Value, 8 * I) and 16#FF#);
            end loop;
         end Word;
         Row_Bytes : constant Ada.Streams.Stream_Element_Offset := 4 * Ada.Streams.Stream_Element_Offset (Width);
         Target, Source : Ada.Streams.Stream_Element_Offset;
      begin
         Bytes (1 .. Header_Bytes) := [others => 0];
         Word (1, Header_Bytes, 4);
         Word (5, Interfaces.Unsigned_32 (Width), 4);
         Word (9, Interfaces.Unsigned_32 (Height), 4);  --  positive: bottom up
         Word (13, 1, 2);   --  planes
         Word (15, 32, 2);  --  bits per pixel; BI_RGB, compression 0
         Word (21, Interfaces.Unsigned_32 (4 * Count), 4);
         for Row in 0 .. Height - 1 loop
            Target := Header_Bytes + 1 + Ada.Streams.Stream_Element_Offset (Height - 1 - Row) * Row_Bytes;
            Source := Pixels'First + Ada.Streams.Stream_Element_Offset (Row) * Row_Bytes;
            for Column in 0 .. Width - 1 loop
               Bytes (Target) := Pixels (Source + 2);
               Bytes (Target + 1) := Pixels (Source + 1);
               Bytes (Target + 2) := Pixels (Source);
               Bytes (Target + 3) := Pixels (Source + 3);
               Target := Target + 4;
               Source := Source + 4;
            end loop;
         end loop;
      end Put_Bitmap;

      procedure Put_Png (Into : System.Address) is
         Bytes : Ada.Streams.Stream_Element_Array (Png'Range)
           with Import, Address => Into;
      begin
         Bytes := Png;
      end Put_Png;
   begin
      if Count > Most_Pixels or else Pixels'Length /= Ada.Streams.Stream_Element_Offset (4 * Count) then
         return False;
      end if;
      Window := Create_Window_Ex (0, Class'Address, System.Null_Address, 0, 0, 0, 0, 0, Message_Only,
                                  System.Null_Address, System.Null_Address, System.Null_Address);
      if Window = System.Null_Address then
         return False;
      end if;
      --  Another program may hold the clipboard for a moment.
      for Attempt in 1 .. 10 loop
         Opened := Open_Clipboard (Window) /= 0;
         exit when Opened;
         Sleep (50);
      end loop;
      if Opened then
         if Empty_Clipboard /= 0 then
            Done := Handed (Cf_Dib, Filled (Interfaces.C.size_t (Header_Bytes + 4 * Count), Put_Bitmap'Access));
            if Done and then Png'Length > 0 then
               declare
                  Format : constant C_UInt := Register_Clipboard_Format (Png_Name'Address);
                  --  The bitmap is there; the PNG beside it is a nicety, so its failure is not one.
                  Ignored_Png : constant Boolean :=
                    Format /= 0 and then Handed (Format, Filled (Png'Length, Put_Png'Access));
               begin
                  null;
               end;
            end if;
         end if;
         Ignored := Close_Clipboard;
      end if;
      Ignored := Destroy_Window (Window);
      return Done;
   end Put;

   procedure Use_Program (Program : String; Arguments : String := "") is
      pragma Unreferenced (Program, Arguments);
   begin
      null;
   end Use_Program;

end Hostkit.Image_Clipboard;
