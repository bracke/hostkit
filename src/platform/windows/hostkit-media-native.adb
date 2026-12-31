with Ada.Strings.UTF_Encoding.Wide_Strings;
with Ada.Strings.Unbounded;
with Ada.Unchecked_Conversion;
with Interfaces.C;
with Hostkit.Media.Commands;
with System.Storage_Elements;
package body Hostkit.Media.Native is
   --  Windows x64 WinRT ABI, with the six IInspectable slots included in method indices.
   package C renames Interfaces.C;
   subtype Ptr is System.Address;
   subtype Code is C.int;
   subtype Word is Interfaces.Unsigned_32;
   subtype Byte is Interfaces.Unsigned_8;
   subtype I64 is Interfaces.Integer_64;
   use type Ptr, Code, I64, Word;
   use Ada.Strings.Unbounded;
   Nil : constant Ptr := System.Null_Address;
   type Tail is array (1 .. 8) of Byte with Convention => C;
   type IID is record
      A : Word;
      B, D : Interfaces.Unsigned_16;
      E : Tail;
   end record with Convention => C;
   Interop : aliased constant IID :=
     (16#DDB0472D#, 16#C911#, 16#4A1F#, [16#86#, 16#D9#, 16#DC#, 16#3D#, 16#71#, 16#A9#, 16#5F#, 16#5A#]);
   Controls_Id : aliased constant IID :=
     (16#99FA3FF4#, 16#1742#, 16#42A6#, [16#90#, 16#2E#, 8, 16#7D#, 16#41#, 16#F9#, 16#65#, 16#EC#]);
   Extended_Id : aliased constant IID :=
     (16#EA98D2F6#, 16#7F3C#, 16#4AF2#, [16#A5#, 16#86#, 16#72#, 16#88#, 16#98#, 8, 16#EF#, 16#B1#]);
   Timeline_Id : aliased constant IID :=
     (16#5125316A#, 16#C3A2#, 16#475B#, [16#85#, 7, 16#93#, 16#53#, 16#4D#, 16#C8#, 16#8F#, 16#15#]);
   Music_Id : aliased constant IID :=
     (16#00368462#, 16#97D3#, 16#44B9#, [16#B0#, 15, 0, 16#8A#, 16#FC#, 16#EF#, 16#AF#, 16#18#]);
   function Init (Mode : Word) return Code with Import, Convention => C, External_Name => "RoInitialize";
   procedure Finish with Import, Convention => C, External_Name => "RoUninitialize";
   function Create (Name : Ptr; Size : Word; Value : out Ptr) return Code
     with Import, Convention => C, External_Name => "WindowsCreateString";
   function Delete (Value : Ptr) return Code
     with Import, Convention => C, External_Name => "WindowsDeleteString";
   function Factory (Name, Kind : Ptr; Result : out Ptr) return Code
     with Import, Convention => C, External_Name => "RoGetActivationFactory";
   function Activate (Name : Ptr; Result : out Ptr) return Code
     with Import, Convention => C, External_Name => "RoActivateInstance";
   function Method (Self : Ptr; Slot : Natural) return Ptr is
      use System.Storage_Elements;
      Address : Ptr with Import, Address => Self;
   begin
      if Self = Nil then
         raise Program_Error;
      end if;
      declare
         Value : Ptr with Import, Address => Address + Storage_Offset (Slot * (Ptr'Size / 8));
      begin
         return Value;
      end;
   end Method;
   type Simple is access function (Self : Ptr) return Code with Convention => C;
   type Get is access function (Self, Result : Ptr) return Code with Convention => C;
   type Pair is access function (Self, Key, Result : Ptr) return Code with Convention => C;
   type Attach is access function (Self, Window, Kind, Result : Ptr) return Code with Convention => C;
   type Set_Int is access function (Self : Ptr; Value : Code) return Code with Convention => C;
   type Set_Bool is access function (Self : Ptr; Value : Byte) return Code with Convention => C;
   type Set_Time is access function (Self : Ptr; Value : I64) return Code with Convention => C;
   type Set_Speed is access function (Self : Ptr; Value : C.double) return Code with Convention => C;
   function Speed is new Ada.Unchecked_Conversion (Ptr, Set_Speed);
   function Call is new Ada.Unchecked_Conversion (Ptr, Simple);
   function Read is new Ada.Unchecked_Conversion (Ptr, Get);
   function Query is new Ada.Unchecked_Conversion (Ptr, Pair);
   function Bind is new Ada.Unchecked_Conversion (Ptr, Attach);
   function Put is new Ada.Unchecked_Conversion (Ptr, Set_Int);
   function Flag is new Ada.Unchecked_Conversion (Ptr, Set_Bool);
   function Time is new Ada.Unchecked_Conversion (Ptr, Set_Time);
   procedure Check (Status : Code) is
   begin
      if Status < 0 then
         raise Program_Error;
      end if;
   end Check;
   procedure Drop (Value : in out Ptr) is
      Ignore : Code with Unreferenced;
   begin
      if Value /= Nil then
         Ignore := Call (Method (Value, 2)) (Value);
         Value := Nil;
      end if;
   end Drop;
   function String_Handle (Value : String) return Ptr is
      Wide : constant Wide_String := Ada.Strings.UTF_Encoding.Wide_Strings.Decode (Value);
      Result : Ptr;
   begin
      Check (Create (Wide'Address, Wide'Length, Result));
      return Result;
   end String_Handle;
   procedure Set_Text (Self : Ptr; Index : Positive; Value : Text) is
      Handle : constant Ptr := String_Handle (To_String (Value));
      Status : constant Code := Read (Method (Self, Index)) (Self, Handle);
   begin
      Check (Delete (Handle));
      Check (Status);
   end Set_Text;

   --  Static delegates stay valid even if the host releases the last reference asynchronously.
   type Methods is array (0 .. 3) of Ptr with Convention => C;
   function Identify (Self, Kind, Result : Ptr) return Code with Convention => C;
   function Identify (Self, Kind, Result : Ptr) return Code is
      Value : Ptr with Import, Address => Result;
      Id : IID with Import, Address => Kind;
      Unknown : constant IID := (0, 0, 0, [16#C0#, 0, 0, 0, 0, 0, 0, 16#46#]);
      Agile : constant IID :=
        (16#94EA2B94#, 16#E9CC#, 16#49E0#, [16#C0#, 16#FF#, 16#EE#, 16#64#, 16#CA#, 16#8F#, 16#5B#, 16#90#]);
   begin
      if Id = Unknown or else Id = Agile then
         Value := Self;
         return 0;
      end if;
      Value := Nil;
      return -2_147_467_262;
   end Identify;
   function Keep (Self : Ptr) return Code with Convention => C;
   function Keep (Self : Ptr) return Code is
      pragma Unreferenced (Self);
   begin
      return 1;
   end Keep;
   function Receive (Self, Sender, Args : Ptr) return Code with Convention => C;
   Table : aliased constant Methods := [Identify'Address, Keep'Address, Keep'Address, Receive'Address];
   Press, Seek_Handler, Rate_Handler : aliased Ptr := Table'Address;
   function Receive (Self, Sender, Args : Ptr) return Code is
      pragma Unreferenced (Sender);
      Value : aliased I64 := 0;
      Multiplier : aliased C.double := 0.0;
      Item : Event;
   begin
      if Self = Rate_Handler'Address then
         Check (Read (Method (Args, 6)) (Args, Multiplier'Address));
         if not Multiplier'Valid then
            return -1;
         end if;
         Item := (Action => Set_Rate, Level => Long_Float (Multiplier), others => <>);
      else
         Check (Read (Method (Args, 6)) (Args, Value'Address));
         if Self = Seek_Handler'Address then
            Item.Action := Set_Position;
            Item.Microseconds := Long_Long_Integer (I64'Max (0, Value / 10));
         else
            Item.Action := (case Value is
                              when 0 => Play, when 1 => Pause, when 2 => Stop, when 6 => Next,
                              when 7 => Previous, when others => None);
         end if;
      end if;
      Commands.Inbox.Post (Item);
      return 0;
   exception
      when others => return -1;
   end Receive;
   Window, Controls, Extended, Updater, Properties, More, Timeline : aliased Ptr := Nil;
   Press_Token, Seek_Token, Rate_Token : aliased I64 := 0;
   Initialized, Listening, Seeking, Rate_Listening : Boolean := False;
   Last : Snapshot;

   type Icon_Data is record
      Size : Word := 0;
      Owner : Ptr := Nil;
      Id : Word := 1;
      Flags : Word := 7;
      Message : Word := 16#823C#;
      Icon : Ptr := Nil;
      Tip : Wide_String (1 .. 128) := [others => Wide_Character'Val (0)];
      State, Mask : Word := 0;
      Info : Wide_String (1 .. 256) := [others => Wide_Character'Val (0)];
      Timeout : Word := 0;
      Caption : Wide_String (1 .. 64) := [others => Wide_Character'Val (0)];
      Options : Word := 0;
      Identifier : IID := (0, 0, 0, [others => 0]);
      Balloon : Ptr := Nil;
   end record with Convention => C;
   Icon : aliased Icon_Data;
   function Notify (Action : Word; Data : Ptr) return Code
     with Import, Convention => C, External_Name => "Shell_NotifyIconW";
   function Subclass (Handle, Handler : Ptr; Id, Ref : I64) return Code
     with Import, Convention => C, External_Name => "SetWindowSubclass";
   function Remove (Handle, Handler : Ptr; Id : I64) return Code
     with Import, Convention => C, External_Name => "RemoveWindowSubclass";
   function Forward (Handle : Ptr; Message : Word; W, L : Ptr) return Ptr
     with Import, Convention => C, External_Name => "DefSubclassProc";
   function Send (Handle : Ptr; Message : Word; W, L : Ptr) return Ptr
     with Import, Convention => C, External_Name => "SendMessageW";
   function Callback (Handle : Ptr; Message : Word; W, L : Ptr; Id, Ref : I64) return Ptr with Convention => C;
   function Callback (Handle : Ptr; Message : Word; W, L : Ptr; Id, Ref : I64) return Ptr is
      pragma Unreferenced (Id, Ref);
      use System.Storage_Elements;
   begin
      if Message = Icon.Message and then To_Integer (W) = 1 then
         case To_Integer (L) is
            when 16#0202# => Commands.Inbox.Post ((Action => Show, others => <>));
            when 16#0205# => Commands.Inbox.Post ((Action => Browse, others => <>));
            when 16#0208# => Commands.Inbox.Post ((Action => Toggle, others => <>));
            when others => null;
         end case;
         return Nil;
      end if;
      return Forward (Handle, Message, W, L);
   exception
      when Commands.Queue_Full => return Nil;
   end Callback;

   procedure Disconnect is
      Ignore : Code with Unreferenced;
   begin
      if Window /= Nil then
         Ignore := Notify (2, Icon'Address);
         Ignore := Remove (Window, Callback'Address, 1);
      end if;
      if Listening then
         Ignore := Time (Method (Controls, 33)) (Controls, Press_Token);
         Listening := False;
      end if;
      if Seeking then
         Ignore := Time (Method (Extended, 14)) (Extended, Seek_Token);
         Seeking := False;
      end if;
      if Rate_Listening then
         Ignore := Time (Method (Extended, 16)) (Extended, Rate_Token);
         Rate_Listening := False;
      end if;
      if Controls /= Nil then
         Ignore := Flag (Method (Controls, 11)) (Controls, 0);
      end if;
      Drop (Timeline);
      Drop (More);
      Drop (Properties);
      Drop (Updater);
      Drop (Extended);
      Drop (Controls);
      if Initialized then
         Finish;
      end if;
      Window := Nil;
      Initialized := False;
      Last := (others => <>);
      Commands.Inbox.Clear;
   end Disconnect;
   procedure Connect (Handle : Ptr; App : Text) is
      Instance, Object : aliased Ptr := Nil;
      Name : Ptr;
      Result : Code;
   begin
      Commands.Inbox.Clear;
      Result := Init (0);
      Initialized := Result >= 0;
      if Result < 0 and then Result /= -2_147_417_850 then
         Check (Result);
      end if;
      Name := String_Handle ("Windows.Media.SystemMediaTransportControls");
      Result := Factory (Name, Interop'Address, Instance);
      Check (Delete (Name));
      Check (Result);
      Result := Bind (Method (Instance, 6)) (Instance, Handle, Controls_Id'Address, Controls'Address);
      Drop (Instance);
      Check (Result);
      Window := Handle;
      Check (Read (Method (Controls, 8)) (Controls, Updater'Address));
      Check (Put (Method (Updater, 7)) (Updater, 1));
      Check (Read (Method (Updater, 12)) (Updater, Properties'Address));
      Result := Query (Method (Properties, 0)) (Properties, Music_Id'Address, More'Address);
      Check (Query (Method (Controls, 32)) (Controls, Press'Address, Press_Token'Address));
      Listening := True;
      if Query (Method (Controls, 0)) (Controls, Extended_Id'Address, Extended'Address) >= 0 then
         Name := String_Handle ("Windows.Media.SystemMediaTransportControlsTimelineProperties");
         Result := Activate (Name, Object);
         Check (Delete (Name));
         if Result >= 0 then
            Result := Query (Method (Object, 0)) (Object, Timeline_Id'Address, Timeline'Address);
            Drop (Object);
         end if;
         Seeking := Query (Method (Extended, 13)) (Extended, Seek_Handler'Address, Seek_Token'Address) >= 0;
         --  ISystemMediaTransportControls2.PlaybackRateChangeRequested.
         Rate_Listening := Query (Method (Extended, 15)) (Extended, Rate_Handler'Address, Rate_Token'Address) >= 0;
      end if;
      Icon.Size := Icon_Data'Size / 8;
      Icon.Owner := Handle;
      declare
         Name : constant Wide_String := Ada.Strings.UTF_Encoding.Wide_Strings.Decode (To_String (App));
         Count : Natural := Natural'Min (Name'Length, Icon.Tip'Length - 1);
      begin
         if Count > 0 and then Wide_Character'Pos (Name (Name'First + Count - 1)) in 16#D800# .. 16#DBFF# then
            Count := Count - 1;
         end if;
         Icon.Tip := [others => Wide_Character'Val (0)];
         Icon.Tip (1 .. Count) := Name (Name'First .. Name'First + Count - 1);
      end;
      Icon.Icon := Send (Window, 16#7F#, Nil, Nil);
      if Subclass (Window, Callback'Address, 1, 0) /= 0 then
         Result := Notify (0, Icon'Address);
      end if;
   end Connect;
   procedure Publish (State : Snapshot) is
      procedure Enable (Slot : Positive; Value : Boolean) is
      begin
         Check (Flag (Method (Controls, Slot)) (Controls, Boolean'Pos (Value)));
      end Enable;
      procedure Stamp (Slot : Positive; Value : Long_Long_Integer) is
      begin
         Check (Time (Method (Timeline, Slot)) (Timeline, I64 (Value) * 10));
      end Stamp;
   begin
      if Last.Generation /= State.Generation or else Last.Title /= State.Title or else
        Last.Album /= State.Album or else Last.Artist /= State.Artist
      then
         Set_Text (Properties, 7, State.Title);
         Set_Text (Properties, 11, State.Artist);
         if More /= Nil then
            Set_Text (More, 7, State.Album);
         end if;
         Check (Call (Method (Updater, 17)) (Updater));
      end if;
      Enable (13, State.Can_Play);
      Enable (15, State.State /= Stopped);
      Enable (17, State.State = Playing);
      Enable (25, State.Has_Previous);
      Enable (27, State.Has_Next);
      Check (Put (Method (Controls, 7)) (Controls, (case State.State is
               when Playing => 3, when Paused => 4, when Stopped => 2)));
      if Extended /= Nil and then (Last.Rate /= State.Rate or else Last.Window = Nil) then
         Check (Speed (Method (Extended, 11)) (Extended, C.double (State.Rate)));
      end if;
      if Timeline /= Nil and then State.Length in 1 .. 900_000_000_000_000_000 then
         Stamp (7, 0);
         Stamp (9, State.Length);
         Stamp (11, 0);
         Stamp (13, (if State.Seekable then State.Length else 0));
         Stamp (15, Long_Long_Integer'Min (State.Length, State.Position));
         Check (Read (Method (Extended, 12)) (Extended, Timeline));
      end if;
      Enable (11, True);
      Last := State;
   end Publish;
   procedure Poll (Enabled : Boolean; State : Snapshot; Item : out Event; Available : out Boolean) is
   begin
      Item := (others => <>);
      if Window /= Nil and then (not Enabled or else State.Window /= Window) then
         Disconnect;
      end if;
      if Enabled and then State.Window /= Nil then
         if Controls = Nil then
            Connect (State.Window, State.App);
            Publish (State);
         elsif Last.State /= State.State or else Last.Generation /= State.Generation or else
           Last.Rate /= State.Rate or else
           Last.Can_Play /= State.Can_Play or else Last.Has_Next /= State.Has_Next or else
           Last.Has_Previous /= State.Has_Previous or else abs (State.Position - Last.Position) >= 500_000
         then
            Publish (State);
         end if;
         Commands.Inbox.Take (State, Item);
      end if;
      Available := Controls /= Nil;
   exception
      when others =>
         Disconnect;
         Available := False;
   end Poll;
end Hostkit.Media.Native;
