--  Windows: sound out through winmm's waveOut, the oldest playing interface
--  the system keeps and the one every version has.
--
--  The stream is opened on the wave mapper -- the system's chosen output --
--  at the caller's rate and channels of sixteen-bit samples, which the
--  mapper converts to whatever the device plays. Four buffers of a
--  twentieth of a second are kept; Write copies into the next free one and
--  queues it, waiting for one to be marked done when all four are queued.
--  With no callback asked (CALLBACK_NULL) the flag on each header is how a
--  buffer is known to be played, so Write polls it, a few milliseconds at a
--  time, and gives up after three seconds with none coming free.
--
--  Played is waveOutGetPosition in samples (TIME_SAMPLES): the frames the
--  device has played since the last reset. Flush is waveOutReset, which
--  stops the sound, marks every buffer done and puts the position back to
--  nothing, so what was heard before it is kept apart and added.
--
--  The structures are WAVEFORMATEX (eighteen bytes, packed), WAVEHDR, of
--  which lpData, dwBufferLength and dwFlags are written and read at their
--  64-bit offsets, and MMTIME, a UINT and an eight-byte union.
with Ada.Unchecked_Conversion;
with Ada.Unchecked_Deallocation;
with Interfaces.C;

package body Hostkit.Audio_Output is

   package C renames Interfaces.C;

   use Ada.Strings.Unbounded;
   use type System.Address;
   use type C.unsigned;
   use type Interfaces.Unsigned_32;
   use type Interfaces.Unsigned_64;
   use type Ada.Streams.Stream_Element_Offset;

   Wave_Mapper  : constant C.unsigned := C.unsigned'Last;
   Done_Flag    : constant Interfaces.Unsigned_32 := 1;
   Time_Samples : constant C.unsigned := 2;
   Buffers      : constant := 4;
   --  A twentieth of a second at the highest rate and the most channels.
   Room_Bytes   : constant := 192_000 / 20 * Most_Channels * 2;

   type Wave_Format is record
      Tag             : Interfaces.Unsigned_16 := 1;
      Channel_Count   : Interfaces.Unsigned_16 := 1;
      Samples_Second  : Interfaces.Unsigned_32 := 8_000;
      Bytes_Second    : Interfaces.Unsigned_32 := 16_000;
      Block_Align     : Interfaces.Unsigned_16 := 2;
      Bits            : Interfaces.Unsigned_16 := 16;
      Extra           : Interfaces.Unsigned_16 := 0;
   end record
     with Convention => C, Pack;

   type Wave_Header is record
      Data      : System.Address := System.Null_Address;
      Length    : Interfaces.Unsigned_32 := 0;
      Recorded  : Interfaces.Unsigned_32 := 0;
      User      : System.Address := System.Null_Address;
      Flags     : Interfaces.Unsigned_32 := 0;
      Loops     : Interfaces.Unsigned_32 := 0;
      Next      : System.Address := System.Null_Address;
      Reserved  : System.Address := System.Null_Address;
   end record
     with Convention => C;

   --  MMTIME: wType, then the union, whose sample member is a DWORD.
   type Media_Time is record
      Kind    : C.unsigned := Time_Samples;
      Samples : Interfaces.Unsigned_32 := 0;
      Rest    : Interfaces.Unsigned_32 := 0;
   end record
     with Convention => C;

   subtype Room is Ada.Streams.Stream_Element_Array (1 .. Room_Bytes);
   type Header_Array is array (1 .. Buffers) of aliased Wave_Header;
   type Room_Array is array (1 .. Buffers) of aliased Room;
   type Flag_Array is array (1 .. Buffers) of Boolean;

   --  A stream's state, on the heap so the headers the system writes into
   --  do not move.
   type State is record
      Handle   : aliased System.Address := System.Null_Address;
      Headers  : Header_Array;
      Rooms    : Room_Array;
      Prepared : Flag_Array := [others => False];
      Next     : Positive := 1;
      Channels : Positive := 1;
      Sent     : Frame_Count := 0;
      Before   : Frame_Count := 0;
      Last     : Frame_Count := 0;
   end record;

   type State_Access is access State;
   procedure Free is new Ada.Unchecked_Deallocation (State, State_Access);
   function To_State is new Ada.Unchecked_Conversion (System.Address, State_Access);
   function To_Address is new Ada.Unchecked_Conversion (State_Access, System.Address);

   function Wave_Out_Count return C.unsigned
     with Import, Convention => Stdcall, External_Name => "waveOutGetNumDevs";

   function Wave_Out_Open
     (Handle : access System.Address; Device : C.unsigned; Format : access constant Wave_Format;
      Callback, Instance : System.Address; Flags : Interfaces.Unsigned_32) return C.unsigned
     with Import, Convention => Stdcall, External_Name => "waveOutOpen";

   function Wave_Out_Prepare (Handle : System.Address; Header : access Wave_Header; Size : C.unsigned)
      return C.unsigned
     with Import, Convention => Stdcall, External_Name => "waveOutPrepareHeader";

   function Wave_Out_Unprepare (Handle : System.Address; Header : access Wave_Header; Size : C.unsigned)
      return C.unsigned
     with Import, Convention => Stdcall, External_Name => "waveOutUnprepareHeader";

   function Wave_Out_Write (Handle : System.Address; Header : access Wave_Header; Size : C.unsigned)
      return C.unsigned
     with Import, Convention => Stdcall, External_Name => "waveOutWrite";

   function Wave_Out_Position (Handle : System.Address; Time : access Media_Time; Size : C.unsigned)
      return C.unsigned
     with Import, Convention => Stdcall, External_Name => "waveOutGetPosition";

   function Wave_Out_Reset (Handle : System.Address) return C.unsigned
     with Import, Convention => Stdcall, External_Name => "waveOutReset";

   function Wave_Out_Close (Handle : System.Address) return C.unsigned
     with Import, Convention => Stdcall, External_Name => "waveOutClose";

   Header_Size : constant C.unsigned := Wave_Header'Size / 8;

   --  Query the endpoint interface, since waveOut numbers can change after a hotplug.
   function Message (Device : C.size_t; Code : C.unsigned; Data : System.Address; Size : C.size_t) return C.unsigned
     with Import, Convention => Stdcall, External_Name => "waveOutMessage";
   function Caps (Device : C.size_t; Data : System.Address; Size : C.unsigned) return C.unsigned
     with Import, Convention => Stdcall, External_Name => "waveOutGetDevCapsW";

   function Identifier (Index : C.unsigned) return String is
      use type Interfaces.Unsigned_16;
      subtype Word is Interfaces.Unsigned_16;
      Id : constant C.size_t := C.size_t (Index);
      Path : array (1 .. 2_048) of Word := [others => 0];
      --  WAVEOUTCAPSW holds 32 UTF-16 units at byte offset 8.
      Info : array (1 .. 42) of Word := [others => 0];
      Name : Unbounded_String := To_Unbounded_String ("wave.");
      Hash : Interfaces.Unsigned_64 := 14_695_981_039_346_656_037;
      Size : aliased Interfaces.Unsigned_32 := 0;
      Hex : constant String := "0123456789abcdef";
   begin
      if Message (Id, 16#080D#, Size'Address, 0) /= 0 or else Size not in 4 .. 4_096
        or else Message (Id, 16#080C#, Path'Address, C.size_t (Size)) /= 0 or else Path (1) = 0
        or else Caps (Id, Info'Address, 84) /= 0
      then
         return "";
      end if;
      for I in 5 .. 36 loop
         exit when Info (I) = 0;
         Append (Name, (if Info (I) in 48 .. 57 | 65 .. 90 | 97 .. 122 then Character'Val (Info (I)) else '_'));
      end loop;
      for Code of Path loop
         exit when Code = 0;
         Hash := (Hash xor Interfaces.Unsigned_64 (Code)) * 1_099_511_628_211;
      end loop;
      Append (Name, '.');
      for J in 1 .. 16 loop
         Append (Name, Hex (1 + Natural (Hash mod 16)));
         Hash := Hash / 16;
      end loop;
      return To_String (Name);
   end Identifier;

   --  Ask WAVE_MAPPER for the preferred waveOut number before resolving its endpoint path.
   function Default_Device return String is
      function Preferred (Device : C.size_t; Code : C.unsigned; Index, Flags : System.Address) return C.unsigned
        with Import, Convention => Stdcall, External_Name => "waveOutMessage";
      Index, Flags : aliased C.unsigned := 0;
   begin
      if Preferred (C.size_t (Wave_Mapper), 16#2015#, Index'Address, Flags'Address) = 0 and then Index < Wave_Out_Count
      then
         return Identifier (Index);
      end if;
      return "";
   end Default_Device;

   function Devices return String_Vectors.Vector is
      List : String_Vectors.Vector;
   begin
      for I in 1 .. C.unsigned'Min (Wave_Out_Count, 64) loop
         declare
            Name : constant String := Identifier (I - 1);
         begin
            if Name /= "" then
               List.Append (To_Unbounded_String (Name));
            end if;
         end;
      end loop;
      return List;
   end Devices;

   function Is_Supported return Boolean is (Wave_Out_Count > 0);

   procedure Open
     (Item     : in out Device;
      Rate     : Sample_Rate;
      Channels : Channel_Count;
      Name     : String;
      Result   : out Outcome;
      Reason   : out Unbounded_String;
      Device_Id : String := "")
   is
      pragma Unreferenced (Name);
      Frame  : constant Interfaces.Unsigned_32 := Interfaces.Unsigned_32 (Channels * 2);
      Format : aliased constant Wave_Format :=
        (Channel_Count => Interfaces.Unsigned_16 (Channels), Samples_Second => Interfaces.Unsigned_32 (Rate),
         Bytes_Second => Interfaces.Unsigned_32 (Rate) * Frame, Block_Align => Interfaces.Unsigned_16 (Frame),
         others => <>);
      Held   : State_Access;
      Code   : C.unsigned;
      Endpoint : C.unsigned := Wave_Mapper;
   begin
      Close (Item);
      if Device_Id /= "" then
         for I in 1 .. C.unsigned'Min (Wave_Out_Count, 64) loop
            if Identifier (I - 1) = Device_Id then
               Endpoint := I - 1;
               exit;
            end if;
         end loop;
         if Endpoint = Wave_Mapper then
            Result := Refused;
            Reason := To_Unbounded_String ("audio endpoint unavailable");
            return;
         end if;
      end if;
      Result := Done;
      Reason := Null_Unbounded_String;
      if not Is_Supported then
         Result := Refused;
         Reason := To_Unbounded_String ("this computer has no sound output");
         return;
      end if;
      Held := new State;
      Held.Channels := Channels;
      Code := Wave_Out_Open (Held.Handle'Access, Endpoint, Format'Access, System.Null_Address,
                             System.Null_Address, 0);
      if Code /= 0 then
         Free (Held);
         Result := Refused;
         Reason := To_Unbounded_String ("waveOutOpen refused the format, error" & Code'Image);
         return;
      end if;
      for I in Held.Headers'Range loop
         --  Done from the start: free to be filled.
         Held.Headers (I).Flags := Done_Flag;
      end loop;
      Item.Stream := To_Address (Held);
   end Open;

   --  The next buffer in turn once the device has played it, waiting at most three seconds.
   function Free_Buffer (Held : State_Access) return Boolean;

   function Free_Buffer (Held : State_Access) return Boolean is
   begin
      for Wait in 1 .. 600 loop
         if (Held.Headers (Held.Next).Flags and Done_Flag) /= 0 then
            return True;
         end if;
         delay 0.005;
      end loop;
      return False;
   end Free_Buffer;

   procedure Write
     (Item   : in out Device;
      Data   : Ada.Streams.Stream_Element_Array;
      Result : out Outcome;
      Reason : out Unbounded_String)
   is
      Held  : constant State_Access := To_State (Item.Stream);
      From  : Ada.Streams.Stream_Element_Offset := Data'First;
      Frame : Ada.Streams.Stream_Element_Offset;
   begin
      Result := Done;
      Reason := Null_Unbounded_String;
      if Held = null then
         Result := Failed;
         Reason := To_Unbounded_String ("not open");
         return;
      end if;
      Frame := Ada.Streams.Stream_Element_Offset (Held.Channels * 2);
      if Data'Length mod Frame /= 0 then
         Result := Failed;
         Reason := To_Unbounded_String ("not whole frames");
         return;
      end if;
      while From <= Data'Last loop
         if not Free_Buffer (Held) then
            Result := Failed;
            Reason := To_Unbounded_String ("the sound output took nothing for three seconds");
            return;
         end if;
         declare
            I     : constant Positive := Held.Next;
            Count : constant Ada.Streams.Stream_Element_Offset :=
              Ada.Streams.Stream_Element_Offset'Min (Data'Last - From + 1, Room_Bytes / Frame * Frame);
            Code  : C.unsigned;
         begin
            if Held.Prepared (I) then
               Code := Wave_Out_Unprepare (Held.Handle, Held.Headers (I)'Access, Header_Size);
               Held.Prepared (I) := False;
            end if;
            Held.Rooms (I) (1 .. Count) := Data (From .. From + Count - 1);
            Held.Headers (I) := (Data => Held.Rooms (I)'Address, Length => Interfaces.Unsigned_32 (Count),
                                 others => <>);
            Code := Wave_Out_Prepare (Held.Handle, Held.Headers (I)'Access, Header_Size);
            if Code = 0 then
               Held.Prepared (I) := True;
               Code := Wave_Out_Write (Held.Handle, Held.Headers (I)'Access, Header_Size);
            end if;
            if Code /= 0 then
               Held.Headers (I).Flags := Done_Flag;
               Result := Failed;
               Reason := To_Unbounded_String ("waveOutWrite failed, error" & Code'Image);
               return;
            end if;
            Held.Sent := Held.Sent + Frame_Count (Count / Frame);
            Held.Next := (if I = Buffers then 1 else I + 1);
            From := From + Count;
         end;
      end loop;
   end Write;

   function Played (Item : Device) return Frame_Count is
      Held : constant State_Access := To_State (Item.Stream);
      Time : aliased Media_Time;
   begin
      if Held = null then
         return 0;
      end if;
      if Wave_Out_Position (Held.Handle, Time'Access, Media_Time'Size / 8) = 0 and then Time.Kind = Time_Samples
      then
         Held.Last :=
           Frame_Count'Min (Held.Sent, Frame_Count'Max (Held.Last, Held.Before + Frame_Count (Time.Samples)));
      end if;
      return Held.Last;
   end Played;

   function Written (Item : Device) return Frame_Count is
     (if Item.Stream = System.Null_Address then 0 else To_State (Item.Stream).Sent);

   procedure Flush (Item : in out Device) is
      Held  : constant State_Access := To_State (Item.Stream);
      Heard : Frame_Count;
   begin
      if Held = null then
         return;
      end if;
      Heard := Played (Item);
      --  The position goes back to nothing whether or not the reset reports success.
      if Wave_Out_Reset (Held.Handle) = 0 then
         Held.Before := Heard;
      end if;
      Held.Sent := Heard;
      Held.Last := Heard;
   end Flush;

   procedure Drain (Item : in out Device; Result : out Outcome) is
      Held : constant State_Access := To_State (Item.Stream);
   begin
      Result := Failed;
      if Held = null then
         return;
      end if;
      --  Four buffers of a twentieth of a second, and three seconds more.
      for Wait in 1 .. 640 loop
         if (for all H of Held.Headers => (H.Flags and Done_Flag) /= 0) then
            Held.Last := Held.Sent;
            Result := Done;
            return;
         end if;
         delay 0.005;
      end loop;
   end Drain;

   procedure Close (Item : in out Device) is
      Held    : State_Access := To_State (Item.Stream);
      Ignored : C.unsigned;
   begin
      if Held = null then
         return;
      end if;
      Ignored := Wave_Out_Reset (Held.Handle);
      for I in Held.Headers'Range loop
         if Held.Prepared (I) then
            Ignored := Wave_Out_Unprepare (Held.Handle, Held.Headers (I)'Access, Header_Size);
         end if;
      end loop;
      Ignored := Wave_Out_Close (Held.Handle);
      Free (Held);
      Item.Stream := System.Null_Address;
   end Close;

   function Is_Open (Item : Device) return Boolean is (Item.Stream /= System.Null_Address);

end Hostkit.Audio_Output;
