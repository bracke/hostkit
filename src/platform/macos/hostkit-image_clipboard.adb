with Interfaces.C;
with Interfaces.C.Strings;
with System;

--  AppKit's general pasteboard, as Preview's Copy fills it: cleared, then the
--  picture put on it as PNG data (public.png), which every Mac program that
--  pastes pictures reads. Each Objective-C message has an import of
--  objc_msgSend with exactly its own arguments and result, as
--  Hostkit.Trash explains: on arm64 a variadic call passes its arguments
--  differently.
package body Hostkit.Image_Clipboard is

   package C renames Interfaces.C;

   use type System.Address;
   use type C.unsigned_char;

   function Objc_Get_Class (Name : C.char_array) return System.Address
     with Import, Convention => C, External_Name => "objc_getClass";

   function Sel_Register_Name (Name : C.char_array) return System.Address
     with Import, Convention => C, External_Name => "sel_registerName";

   function Autorelease_Pool_Push return System.Address
     with Import, Convention => C, External_Name => "objc_autoreleasePoolPush";

   procedure Autorelease_Pool_Pop (Pool : System.Address)
     with Import, Convention => C, External_Name => "objc_autoreleasePoolPop";

   --  [NSPasteboard generalPasteboard]
   function Send (Receiver : System.Address; Selector : System.Address) return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [pasteboard clearContents]
   function Send_Long (Receiver : System.Address; Selector : System.Address) return C.long
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [NSString stringWithUTF8String:]
   function Send_C_String (Receiver : System.Address; Selector : System.Address; Text : C.Strings.chars_ptr)
     return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [NSData dataWithBytes:length:]
   function Send_Bytes
     (Receiver : System.Address; Selector : System.Address; Bytes : System.Address; Length : C.unsigned_long)
      return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [pasteboard setData:forType:]
   function Send_Set_Data
     (Receiver : System.Address; Selector : System.Address; Data, Kind : System.Address) return C.unsigned_char
     with Import, Convention => C, External_Name => "objc_msgSend";

   function Put (Width, Height : Positive; Pixels, Png : Ada.Streams.Stream_Element_Array) return Boolean is
      pragma Unreferenced (Pixels);
      Pool : System.Address;
      Board, Data, Kind : System.Address;
      Name : C.Strings.chars_ptr;
      Done : Boolean := False;
      Ignored : C.long;
   begin
      if Png'Length = 0 or else Width * Height > Most_Pixels
        or else Objc_Get_Class (C.To_C ("NSPasteboard")) = System.Null_Address
      then
         return False;
      end if;
      Pool := Autorelease_Pool_Push;
      Board := Send (Objc_Get_Class (C.To_C ("NSPasteboard")), Sel_Register_Name (C.To_C ("generalPasteboard")));
      if Board /= System.Null_Address then
         Data := Send_Bytes (Objc_Get_Class (C.To_C ("NSData")), Sel_Register_Name (C.To_C ("dataWithBytes:length:")),
                             Png (Png'First)'Address, C.unsigned_long (Png'Length));
         Name := C.Strings.New_String ("public.png");
         Kind := Send_C_String (Objc_Get_Class (C.To_C ("NSString")),
                                Sel_Register_Name (C.To_C ("stringWithUTF8String:")), Name);
         C.Strings.Free (Name);
         if Data /= System.Null_Address and then Kind /= System.Null_Address then
            Ignored := Send_Long (Board, Sel_Register_Name (C.To_C ("clearContents")));
            Done := Send_Set_Data (Board, Sel_Register_Name (C.To_C ("setData:forType:")), Data, Kind) /= 0;
         end if;
      end if;
      Autorelease_Pool_Pop (Pool);
      return Done;
   end Put;

   procedure Use_Program (Program : String; Arguments : String := "") is
      pragma Unreferenced (Program, Arguments);
   begin
      null;
   end Use_Program;

end Hostkit.Image_Clipboard;
