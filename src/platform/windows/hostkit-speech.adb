with Ada.Unchecked_Conversion;
with Ada.Unchecked_Deallocation;
with Interfaces;
with Interfaces.C;
with System;
with System.Address_To_Access_Conversions;
with System.Storage_Elements;
with Hostkit.Speech.Voices;
with Hostkit.Windows_Paths;

--  SAPI's SpVoice, created on a task of this package's in the multithreaded apartment, so no
--  message pump is needed: SpVoice is a free-threaded object and speaks asynchronously on a
--  thread of its own.
package body Hostkit.Speech is

   use type Interfaces.Unsigned_32;
   use type Interfaces.C.unsigned_long;
   use type System.Address;

   subtype C_DWord is Interfaces.C.unsigned_long;
   subtype HRESULT is Interfaces.Unsigned_32;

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

   --  {96749377-3391-11D2-9EE3-00C04F797396}
   CLSID_Sp_Voice : aliased constant GUID :=
     (16#9674_9377#, 16#3391#, 16#11D2#, [16#9E#, 16#E3#, 16#00#, 16#C0#, 16#4F#, 16#79#, 16#73#, 16#96#]);

   --  {6C44DF74-72B9-4992-A1EC-EF996E0422D4}
   IID_Sp_Voice : aliased constant GUID :=
     (16#6C44_DF74#, 16#72B9#, 16#4992#, [16#A1#, 16#EC#, 16#EF#, 16#99#, 16#6E#, 16#04#, 16#22#, 16#D4#]);

   function Co_Initialize_Ex (Reserved : System.Address; Model : C_DWord) return HRESULT
     with Import, Convention => Stdcall, External_Name => "CoInitializeEx";

   function Co_Create_Instance
     (Class   : access constant GUID;
      Outer   : System.Address;
      Context : C_DWord;
      Iid     : access constant GUID;
      Object  : access System.Address)
      return HRESULT
     with Import, Convention => Stdcall, External_Name => "CoCreateInstance";

   Coinit_Multithreaded : constant C_DWord := 16#0#;
   Clsctx_All           : constant C_DWord := 16#17#;

   --  SPF_ASYNC: return at once; SPF_PURGEBEFORESPEAK: drop what is being spoken;
   --  SPF_IS_XML: SAPI markup, made by Voices.Sapi_Markup with the text escaped in it.
   Spf_Async              : constant C_DWord := 16#01#;
   Spf_Purge_Before_Speak : constant C_DWord := 16#02#;
   Spf_Is_Xml             : constant C_DWord := 16#08#;

   function Resolve_Locale_Name
     (Name : System.Address; Resolved : System.Address; Size : Interfaces.C.int) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "ResolveLocaleName";

   function Locale_Name_To_LCID (Name : System.Address; Flags : C_DWord) return C_DWord
     with Import, Convention => Stdcall, External_Name => "LocaleNameToLCID";

   --  The Windows language id of an ISO language code, "de" taken as the
   --  locale Windows resolves it to (de-DE); 0 where Windows knows none.
   function Language_Id (Language : String) return Natural is
      use type Interfaces.C.int;
      Name : aliased Wide_String := Hostkit.Windows_Paths.From_UTF_8 (Language) & Wide_Character'Val (0);
      Resolved : aliased Wide_String (1 .. 85) := [others => Wide_Character'Val (0)];
   begin
      if Resolve_Locale_Name (Name'Address, Resolved'Address, Resolved'Length) = 0
        or else Resolved (1) = Wide_Character'Val (0)
      then
         return 0;
      end if;
      return Natural (Locale_Name_To_LCID (Resolved'Address, 0) mod 16#1_0000#);
   end Language_Id;

   --  A vtable slot of a COM object: its first word points at the table.
   package Address_Cells is new System.Address_To_Access_Conversions (System.Address);

   function Slot (Object : System.Address; Index : Natural) return System.Address is
      Table : constant System.Address := Address_Cells.To_Pointer (Object).all;
   begin
      return Address_Cells.To_Pointer
        (System.Storage_Elements."+"
           (Table, System.Storage_Elements.Storage_Offset (Index * (System.Address'Size / 8)))).all;
   end Slot;

   type Speak_Method is access function
     (This : System.Address; Text : System.Address; Flags : C_DWord; Stream : System.Address) return HRESULT
     with Convention => Stdcall;

   function To_Speak is new Ada.Unchecked_Conversion (System.Address, Speak_Method);

   --  ISpVoice::Speak: IUnknown 0 .. 2, ISpNotifySource 3 .. 9, ISpEventSource 10 .. 12, then
   --  SetOutput, GetOutputObjectToken, GetOutputStream, Pause, Resume, SetVoice, GetVoice, Speak.
   Speak_Slot : constant := 20;

   type Wait_Method is access function (This : System.Address; Milliseconds : C_DWord) return HRESULT
     with Convention => Stdcall;

   function To_Wait is new Ada.Unchecked_Conversion (System.Address, Wait_Method);

   --  ISpVoice::WaitUntilDone, after Speak: SpeakStream, GetStatus, Skip, SetPriority,
   --  GetPriority, SetAlertBoundary, GetAlertBoundary, SetRate, GetRate, SetVolume, GetVolume.
   --  S_OK once all is spoken, S_FALSE while it is not.
   Wait_Slot : constant := 32;
   S_False : constant HRESULT := 1;

   type Text_Access is access Wide_String;
   procedure Free is new Ada.Unchecked_Deallocation (Wide_String, Text_Access);

   task Voice is
      entry Say (Text : Wide_String; Accepted : out Boolean);
      entry Busy (Speaking : out Boolean);
   end Voice;

   task body Voice is
      Object : aliased System.Address := System.Null_Address;
      --  The text being spoken: SpVoice reads it while it speaks, so it lives until the next
      --  one has purged it.
      Held : Text_Access;
      Ready : Boolean := False;
   begin
      --  S_FALSE (already initialised) is a success; RPC_E_CHANGED_MODE cannot happen on a
      --  thread nothing else has initialised.
      if not Failed (Co_Initialize_Ex (System.Null_Address, Coinit_Multithreaded)) then
         Ready := not Failed (Co_Create_Instance (CLSID_Sp_Voice'Access, System.Null_Address, Clsctx_All,
                                                  IID_Sp_Voice'Access, Object'Access))
           and then Object /= System.Null_Address;
      end if;
      loop
         select
            accept Say (Text : Wide_String; Accepted : out Boolean) do
               Accepted := False;
               if Ready then
                  if Text'Length = 0 then
                     Accepted := not Failed (To_Speak (Slot (Object, Speak_Slot))
                                             (Object, System.Null_Address, Spf_Purge_Before_Speak,
                                              System.Null_Address));
                  else
                     declare
                        Next : Text_Access := new Wide_String'(Text & Wide_Character'Val (0));
                     begin
                        Accepted := not Failed
                          (To_Speak (Slot (Object, Speak_Slot))
                             (Object, Next.all'Address, Spf_Async + Spf_Purge_Before_Speak + Spf_Is_Xml,
                              System.Null_Address));
                        if Accepted then
                           --  Speaking it purged the old text, which nothing reads any more.
                           Free (Held);
                           Held := Next;
                        else
                           Free (Next);
                        end if;
                     end;
                  end if;
               end if;
            end Say;
         or
            accept Busy (Speaking : out Boolean) do
               Speaking := Ready and then To_Wait (Slot (Object, Wait_Slot)) (Object, 0) = S_False;
            end Busy;
         or
            terminate;
         end select;
      end loop;
   end Voice;

   function Speak (Text : String; Language : String := ""; Rate : Speech_Rate := 100) return Boolean is
      Plain_Language : constant Boolean := Language'Length in 1 .. 16
        and then (for all C of Language => C in 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-');
      Accepted : Boolean;
   begin
      if Text'Length = 0 or else Text'Length > Max_Text or else (for some C of Text => C = ASCII.NUL) then
         return False;
      end if;
      Voice.Say (Hostkit.Windows_Paths.From_UTF_8
                   (Hostkit.Speech.Voices.Sapi_Markup
                      (Text, (if Plain_Language then Language_Id (Language) else 0), Rate)),
                 Accepted);
      return Accepted;
   end Speak;

   function Speaking return Boolean is
      Result : Boolean;
   begin
      Voice.Busy (Result);
      return Result;
   end Speaking;

   function Failed return Boolean is (False);

   procedure Use_Program (Program : String) is null;

   procedure Stop is
      Ignored : Boolean;
   begin
      Voice.Say ("", Ignored);
   end Stop;

end Hostkit.Speech;
