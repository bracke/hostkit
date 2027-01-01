with Ada.Strings.UTF_Encoding;
with Interfaces.C;
with System;
with System.Storage_Elements;
with Hostkit.Windows_Paths;

--  "HTML Format" and CF_UNICODETEXT through user32's clipboard, opened as
--  Hostkit.Image_Clipboard opens it: on a message-only window of the calling thread.
package body Hostkit.Rich_Clipboard is

   use type Interfaces.C.int;
   use type Interfaces.C.unsigned;
   use type Interfaces.C.size_t;
   use type System.Address;
   use type System.Storage_Elements.Integer_Address;

   subtype C_DWord is Interfaces.C.unsigned_long;
   subtype C_UInt is Interfaces.C.unsigned;
   subtype BOOL is Interfaces.C.int;

   function Windows_Document (Fragment : String) return String is separate;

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
   Cf_Unicode_Text : constant C_UInt := 13;

   --  Moveable global memory holding Bytes (Count of them), or null.
   function Filled (Data : System.Address; Count : Interfaces.C.size_t) return System.Address is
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
      declare
         Target : System.Storage_Elements.Storage_Array (1 .. System.Storage_Elements.Storage_Offset (Count))
           with Import, Address => Into;
         Source : System.Storage_Elements.Storage_Array (1 .. System.Storage_Elements.Storage_Offset (Count))
           with Import, Address => Data;
      begin
         Target := Source;
      end;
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

   --  Plain with each line feed as CR LF, as Windows' text is.
   function Lines (Plain : String) return String is
      Result : String (1 .. 2 * Plain'Length);
      Last : Natural := 0;
      Previous : Character := ASCII.NUL;
   begin
      for C of Plain loop
         if C = ASCII.LF and then Previous /= ASCII.CR then
            Last := Last + 1;
            Result (Last) := ASCII.CR;
         end if;
         Last := Last + 1;
         Result (Last) := C;
         Previous := C;
      end loop;
      return Result (1 .. Last);
   end Lines;

   function Put (Fragment, Plain : String) return Boolean is
      Class : aliased Wide_String := "STATIC" & Wide_Character'Val (0);
      Html_Name : aliased Wide_String := Hostkit.Windows_Paths.From_UTF_8 ("HTML Format") & Wide_Character'Val (0);
      Window : System.Address;
      Opened : Boolean := False;
      Done : Boolean := False;
      Ignored : BOOL;
   begin
      if Fragment'Length + Plain'Length > Most_Bytes then
         return False;
      end if;
      declare
         Text : aliased constant Wide_String :=
           Hostkit.Windows_Paths.From_UTF_8 (Lines (Plain)) & Wide_Character'Val (0);
         Document : aliased constant String := Windows_Document (Fragment) & ASCII.NUL;
      begin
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
               declare
                  Format : constant C_UInt := Register_Clipboard_Format (Html_Name'Address);
               begin
                  Done := Handed (Cf_Unicode_Text, Filled (Text'Address, 2 * Text'Length))
                    and then Format /= 0
                    and then Handed (Format, Filled (Document'Address, Document'Length));
               end;
            end if;
            Ignored := Close_Clipboard;
         end if;
         Ignored := Destroy_Window (Window);
      end;
      return Done;
   exception
      --  Text that is not UTF-8, found before any window or clipboard is opened.
      when Ada.Strings.UTF_Encoding.Encoding_Error =>
         return False;
   end Put;

   procedure Use_Selection (Name : String) is
      pragma Unreferenced (Name);
   begin
      null;
   end Use_Selection;

end Hostkit.Rich_Clipboard;
