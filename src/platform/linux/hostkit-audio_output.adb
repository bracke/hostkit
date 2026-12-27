--  Linux: sound out through PulseAudio's simple library, opened by name.
--
--  libpulse-simple for pa_simple_new, pa_simple_write, pa_simple_get_latency,
--  pa_simple_flush and pa_simple_free, and libpulse, which it depends on and
--  so is already loaded once it is, for pa_strerror. PipeWire's
--  pipewire-pulse answers the same protocol, so this is how a PipeWire host
--  plays too.
--
--  The structures passed are pa_sample_spec -- an int format, a uint32
--  rate, a uint8 channel count, twelve bytes with its padding -- and
--  pa_buffer_attr, five uint32s: tlength asks the server to keep a tenth of
--  a second queued, so pa_simple_write waits while it holds that much, and
--  prebuf of one frame starts the stream at the first frame and, after it
--  ran dry, again at the next -- rather than letting it run on into silence
--  and skip what comes after. The rest are left to the server (-1).
--
--  pa_simple_drain waits until the server has played what it was given.
--
--  pa_simple_get_latency answers, in microseconds, how long what was
--  written takes to be heard: what the server holds and what the device
--  holds, never less than nothing. Played is what was written less that,
--  kept between the last answer and what was written. Checked on Linux with
--  PipeWire 1.x's pipewire-pulse.
with Ada.Unchecked_Conversion;
with Ada.Unchecked_Deallocation;
with Interfaces.C.Strings;

package body Hostkit.Audio_Output is

   package C renames Interfaces.C;
   use Ada.Strings.Unbounded;

   use type System.Address;
   use type C.int;
   use type Interfaces.Unsigned_32;
   use type Interfaces.Unsigned_64;
   use type Ada.Streams.Stream_Element_Offset;

   RTLD_NOW    : constant C.int := 2;
   RTLD_GLOBAL : constant C.int := 16#100#;

   function dlopen (Name : C.Strings.chars_ptr; Flags : C.int) return System.Address
     with Import, Convention => C, External_Name => "dlopen";

   function dlsym (Handle : System.Address; Name : C.Strings.chars_ptr) return System.Address
     with Import, Convention => C, External_Name => "dlsym";

   --  PA_STREAM_PLAYBACK and PA_SAMPLE_S16LE.
   Playback_Direction : constant C.int := 1;
   Signed_16_Little   : constant C.int := 3;

   --  What the server is left to choose.
   Server_Chooses : constant Interfaces.Unsigned_32 := Interfaces.Unsigned_32'Last;

   type Sample_Spec is record
      Format   : C.int;
      Rate     : Interfaces.Unsigned_32;
      Channels : Interfaces.Unsigned_8;
   end record
     with Convention => C;

   type Buffer_Attributes is record
      Max_Length, Target_Length, Pre_Buffer, Min_Request, Fragment : Interfaces.Unsigned_32;
   end record
     with Convention => C;

   type New_Function is access function
     (Server      : C.Strings.chars_ptr;
      Name        : C.Strings.chars_ptr;
      Direction   : C.int;
      Device_Name : C.Strings.chars_ptr;
      Stream_Name : C.Strings.chars_ptr;
      Spec        : access constant Sample_Spec;
      Map         : System.Address;
      Attributes  : access constant Buffer_Attributes;
      Error       : access C.int) return System.Address
     with Convention => C;

   type Write_Function is access function
     (Stream : System.Address;
      Data   : System.Address;
      Bytes  : C.size_t;
      Error  : access C.int) return C.int
     with Convention => C;

   type Latency_Function is access function
     (Stream : System.Address; Error : access C.int) return Interfaces.Unsigned_64
     with Convention => C;

   type Flush_Function is access function
     (Stream : System.Address; Error : access C.int) return C.int
     with Convention => C;

   type Free_Function is access procedure (Stream : System.Address)
     with Convention => C;

   type Error_Text_Function is access function (Error : C.int) return C.Strings.chars_ptr
     with Convention => C;

   function To_New is new Ada.Unchecked_Conversion (System.Address, New_Function);
   function To_Write is new Ada.Unchecked_Conversion (System.Address, Write_Function);
   function To_Latency is new Ada.Unchecked_Conversion (System.Address, Latency_Function);
   function To_Flush is new Ada.Unchecked_Conversion (System.Address, Flush_Function);
   function To_Free is new Ada.Unchecked_Conversion (System.Address, Free_Function);
   function To_Error_Text is new Ada.Unchecked_Conversion (System.Address, Error_Text_Function);

   --  The library's calls, found once.
   protected Library is
      procedure Ensure;
      function Found return Boolean;
   private
      Tried : Boolean := False;
      Ready : Boolean := False;
   end Library;

   Simple_New     : New_Function;
   Simple_Write   : Write_Function;
   Simple_Latency : Latency_Function;
   Simple_Flush   : Flush_Function;
   Simple_Drain   : Flush_Function;
   Simple_Free    : Free_Function;
   Error_Text     : Error_Text_Function;

   protected body Library is
      procedure Ensure is
         function Symbol (Handle : System.Address; Name : String) return System.Address is
            Text   : C.Strings.chars_ptr := C.Strings.New_String (Name);
            Result : constant System.Address := dlsym (Handle, Text);
         begin
            C.Strings.Free (Text);
            return Result;
         end Symbol;

         function Load (Name : String) return System.Address is
            Text   : C.Strings.chars_ptr := C.Strings.New_String (Name);
            Result : constant System.Address := dlopen (Text, RTLD_NOW + RTLD_GLOBAL);
         begin
            C.Strings.Free (Text);
            return Result;
         end Load;

         Simple, Pulse : System.Address;
      begin
         if Tried then
            return;
         end if;
         Tried := True;
         Simple := Load ("libpulse-simple.so.0");
         Pulse := Load ("libpulse.so.0");
         if Simple = System.Null_Address or else Pulse = System.Null_Address then
            return;
         end if;
         declare
            Found : constant array (1 .. 7) of System.Address :=
              [Symbol (Simple, "pa_simple_new"), Symbol (Simple, "pa_simple_write"),
               Symbol (Simple, "pa_simple_get_latency"), Symbol (Simple, "pa_simple_flush"),
               Symbol (Simple, "pa_simple_free"), Symbol (Pulse, "pa_strerror"),
               Symbol (Simple, "pa_simple_drain")];
         begin
            if (for some A of Found => A = System.Null_Address) then
               return;
            end if;
            Simple_New := To_New (Found (1));
            Simple_Write := To_Write (Found (2));
            Simple_Latency := To_Latency (Found (3));
            Simple_Flush := To_Flush (Found (4));
            Simple_Free := To_Free (Found (5));
            Error_Text := To_Error_Text (Found (6));
            Simple_Drain := To_Flush (Found (7));
            Ready := True;
         end;
      end Ensure;

      function Found return Boolean is (Ready);
   end Library;

   --  A stream and its counts, on the heap so that Played, which may not
   --  change the Device, can keep its last answer.
   type State is record
      Stream   : System.Address := System.Null_Address;
      Rate     : Positive := 8_000;
      Channels : Positive := 1;
      Sent     : Frame_Count := 0;
      Last     : Frame_Count := 0;
   end record;

   type State_Access is access all State;
   procedure Free is new Ada.Unchecked_Deallocation (State, State_Access);
   function To_State is new Ada.Unchecked_Conversion (System.Address, State_Access);
   function To_Address is new Ada.Unchecked_Conversion (State_Access, System.Address);

   function Is_Supported return Boolean is
   begin
      Library.Ensure;
      return Library.Found;
   end Is_Supported;

   function Server_Reason (Code : C.int) return String is
      Text : constant C.Strings.chars_ptr := Error_Text (Code);
   begin
      return (if C.Strings."=" (Text, C.Strings.Null_Ptr) then "error" & Code'Image else C.Strings.Value (Text));
   end Server_Reason;

   procedure Open
     (Item     : in out Device;
      Rate     : Sample_Rate;
      Channels : Channel_Count;
      Name     : String;
      Result   : out Outcome;
      Reason   : out Unbounded_String)
   is
      Frame      : constant Interfaces.Unsigned_32 := Interfaces.Unsigned_32 (Channels * 2);
      Spec       : aliased constant Sample_Spec :=
        (Signed_16_Little, Interfaces.Unsigned_32 (Rate), Interfaces.Unsigned_8 (Channels));
      Attributes : aliased constant Buffer_Attributes :=
        (Max_Length => Server_Chooses, Target_Length => Interfaces.Unsigned_32 (Rate / 10) * Frame,
         Pre_Buffer => Frame, Min_Request => Server_Chooses, Fragment => Server_Chooses);
      Error      : aliased C.int := 0;
      Program    : C.Strings.chars_ptr := C.Strings.New_String (if Name = "" then "hostkit" else Name);
      Stream     : C.Strings.chars_ptr := C.Strings.New_String ("playback");
      Opened     : System.Address;
   begin
      Close (Item);
      Result := Done;
      Reason := Null_Unbounded_String;
      if not Is_Supported then
         Result := Unsupported;
         Reason := To_Unbounded_String ("libpulse-simple is not installed");
      else
         Opened := Simple_New
           (C.Strings.Null_Ptr, Program, Playback_Direction, C.Strings.Null_Ptr, Stream, Spec'Access,
            System.Null_Address, Attributes'Access, Error'Access);
         if Opened = System.Null_Address then
            Result := Refused;
            Reason := To_Unbounded_String (Server_Reason (Error));
         else
            Item.Stream := To_Address (new State'(Stream => Opened, Rate => Rate, Channels => Channels, others => <>));
         end if;
      end if;
      C.Strings.Free (Program);
      C.Strings.Free (Stream);
   end Open;

   procedure Write
     (Item   : in out Device;
      Data   : Ada.Streams.Stream_Element_Array;
      Result : out Outcome;
      Reason : out Unbounded_String)
   is
      Held  : constant State_Access := To_State (Item.Stream);
      Error : aliased C.int := 0;
   begin
      Result := Done;
      Reason := Null_Unbounded_String;
      if Held = null then
         Result := Failed;
         Reason := To_Unbounded_String ("not open");
      elsif Data'Length mod Ada.Streams.Stream_Element_Offset (Held.Channels * 2) /= 0 then
         Result := Failed;
         Reason := To_Unbounded_String ("not whole frames");
      elsif Data'Length > 0 then
         if Simple_Write (Held.Stream, Data'Address, C.size_t (Data'Length), Error'Access) < 0 then
            Result := Failed;
            Reason := To_Unbounded_String (Server_Reason (Error));
         else
            Held.Sent := Held.Sent + Frame_Count (Data'Length) / Frame_Count (Held.Channels * 2);
         end if;
      end if;
   end Write;

   function Played (Item : Device) return Frame_Count is
      Held  : constant State_Access := To_State (Item.Stream);
      Error : aliased C.int := 0;
   begin
      if Held = null then
         return 0;
      end if;
      declare
         Wait : constant Interfaces.Unsigned_64 := Simple_Latency (Held.Stream, Error'Access);
         --  The server cannot tell (all ones): what was answered last stands.
         Queued : constant Frame_Count :=
           (if Wait = Interfaces.Unsigned_64'Last then Held.Sent - Held.Last
            else Wait * Frame_Count (Held.Rate) / 1_000_000);
         Now : constant Frame_Count := (if Queued >= Held.Sent then 0 else Held.Sent - Queued);
      begin
         Held.Last := Frame_Count'Min (Held.Sent, Frame_Count'Max (Held.Last, Now));
         return Held.Last;
      end;
   end Played;

   function Written (Item : Device) return Frame_Count is
     (if Item.Stream = System.Null_Address then 0 else To_State (Item.Stream).Sent);

   procedure Flush (Item : in out Device) is
      Held  : constant State_Access := To_State (Item.Stream);
      Error : aliased C.int := 0;
      Heard : Frame_Count;
      Ignored : C.int;
   begin
      if Held /= null then
         Heard := Played (Item);
         Ignored := Simple_Flush (Held.Stream, Error'Access);
         Held.Sent := Heard;
         Held.Last := Heard;
      end if;
   end Flush;

   procedure Drain (Item : in out Device; Result : out Outcome) is
      Held  : constant State_Access := To_State (Item.Stream);
      Error : aliased C.int := 0;
   begin
      Result := Done;
      if Held = null then
         Result := Failed;
      elsif Simple_Drain (Held.Stream, Error'Access) < 0 then
         Result := Failed;
      else
         Held.Last := Held.Sent;
      end if;
   end Drain;

   procedure Close (Item : in out Device) is
      Held : State_Access := To_State (Item.Stream);
   begin
      if Held /= null then
         Simple_Free (Held.Stream);
         Free (Held);
         Item.Stream := System.Null_Address;
      end if;
   end Close;

   function Is_Open (Item : Device) return Boolean is (Item.Stream /= System.Null_Address);

end Hostkit.Audio_Output;
