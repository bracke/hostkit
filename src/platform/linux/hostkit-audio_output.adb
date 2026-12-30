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

   type Mainloop_New_Function is access function return System.Address with Convention => C;
   type Address_Of_Function is access function (Item : System.Address) return System.Address with Convention => C;
   type Context_New_Function is access function
     (Api : System.Address; Name : C.Strings.chars_ptr) return System.Address with Convention => C;
   type Connect_Function is access function
     (Context : System.Address; Server : C.Strings.chars_ptr; Flags : C.int; Spawn : System.Address) return C.int
     with Convention => C;
   type State_Function is access function (Item : System.Address) return C.int with Convention => C;
   type Iterate_Function is access function
     (Loop_Item : System.Address; Block : C.int; Result : System.Address) return C.int with Convention => C;
   type Sink_Callback is access procedure
     (Context : System.Address; Info : System.Address; Last : C.int; User : System.Address) with Convention => C;
   type Server_Callback is access procedure (Context, Info, User : System.Address) with Convention => C;
   type Server_Function is access function
     (Context : System.Address; Callback : Server_Callback; User : System.Address)
      return System.Address with Convention => C;
   function To_Server is new Ada.Unchecked_Conversion (System.Address, Server_Function);
   Get_Server : Server_Function;
   type List_Sinks_Function is access function
     (Context : System.Address; Callback : Sink_Callback; User : System.Address)
      return System.Address with Convention => C;
   type Release_Function is access procedure (Item : System.Address) with Convention => C;

   function To_Mainloop_New is new Ada.Unchecked_Conversion (System.Address, Mainloop_New_Function);
   function To_Address_Of is new Ada.Unchecked_Conversion (System.Address, Address_Of_Function);
   function To_Context_New is new Ada.Unchecked_Conversion (System.Address, Context_New_Function);
   function To_Connect is new Ada.Unchecked_Conversion (System.Address, Connect_Function);
   function To_Pulse_State is new Ada.Unchecked_Conversion (System.Address, State_Function);
   function To_Iterate is new Ada.Unchecked_Conversion (System.Address, Iterate_Function);
   function To_List_Sinks is new Ada.Unchecked_Conversion (System.Address, List_Sinks_Function);
   function To_Release is new Ada.Unchecked_Conversion (System.Address, Release_Function);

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

   Mainloop_New : Mainloop_New_Function;
   Mainloop_Api : Address_Of_Function;
   Mainloop_Iterate : Iterate_Function;
   Mainloop_Free : Release_Function;
   Context_New : Context_New_Function;
   Context_Connect : Connect_Function;
   Context_State : State_Function;
   Context_Disconnect, Context_Release : Release_Function;
   Get_Sinks : List_Sinks_Function;
   Operation_State : State_Function;
   Operation_Release : Release_Function;
   Introspects : Boolean := False;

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
         declare
            Found : constant array (1 .. 12) of System.Address :=
              [Symbol (Pulse, "pa_mainloop_new"), Symbol (Pulse, "pa_mainloop_get_api"),
               Symbol (Pulse, "pa_mainloop_iterate"), Symbol (Pulse, "pa_mainloop_free"),
               Symbol (Pulse, "pa_context_new"), Symbol (Pulse, "pa_context_connect"),
               Symbol (Pulse, "pa_context_get_state"), Symbol (Pulse, "pa_context_disconnect"),
               Symbol (Pulse, "pa_context_unref"), Symbol (Pulse, "pa_context_get_sink_info_list"),
               Symbol (Pulse, "pa_operation_get_state"), Symbol (Pulse, "pa_operation_unref")];
         begin
            if (for all A of Found => A /= System.Null_Address) then
               Mainloop_New := To_Mainloop_New (Found (1));
               Mainloop_Api := To_Address_Of (Found (2));
               Mainloop_Iterate := To_Iterate (Found (3));
               Mainloop_Free := To_Release (Found (4));
               Context_New := To_Context_New (Found (5));
               Context_Connect := To_Connect (Found (6));
               Context_State := To_Pulse_State (Found (7));
               Context_Disconnect := To_Release (Found (8));
               Context_Release := To_Release (Found (9));
               Get_Sinks := To_List_Sinks (Found (10));
               Operation_State := To_Pulse_State (Found (11));
               Operation_Release := To_Release (Found (12));
               declare
                  Address : constant System.Address := Symbol (Pulse, "pa_context_get_server_info");
               begin
                  if Address /= System.Null_Address then
                     Get_Server := To_Server (Address);
                  end if;
               end;
               Introspects := True;
            end if;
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

   --  The first field of pa_sink_info is the unique sink name.
   type Sink_Prefix is record
      Name : C.Strings.chars_ptr;
   end record with Convention => C;
   type Sink_Access is access all Sink_Prefix;
   function As_Sink is new Ada.Unchecked_Conversion (System.Address, Sink_Access);

   type Lookup is record
      Names : String_Vectors.Vector;
      Finished, Failed : Boolean := False;
   end record;
   type Lookup_Access is access all Lookup;
   function To_Lookup is new Ada.Unchecked_Conversion (System.Address, Lookup_Access);

   procedure On_Sink (Context : System.Address; Info : System.Address; Last : C.int; User : System.Address)
     with Convention => C;

   procedure On_Sink (Context : System.Address; Info : System.Address; Last : C.int; User : System.Address) is
      pragma Unreferenced (Context);
      Answer : constant Lookup_Access := To_Lookup (User);
   begin
      if Last /= 0 then
         Answer.Finished := Last > 0;
      elsif Info /= System.Null_Address and then Answer.Names.Last_Index < 64 then
         declare
            Name : constant C.Strings.chars_ptr := As_Sink (Info).Name;
         begin
            if not C.Strings."=" (Name, C.Strings.Null_Ptr) then
               declare
                  Id : constant String := C.Strings.Value (Name, 256);
               begin
                  if Id'Length in 1 .. 255 then
                     Answer.Names.Append (To_Unbounded_String (Id));
                  end if;
               end;
            end if;
         end;
      end if;
   exception
      when others =>
         --  Never unwind an Ada exception through the C event pump.
         Answer.Failed := True;
   end On_Sink;

   --  The context's ready, failed and terminated states, and an
   --  operation's running one.
   Context_Ready  : constant C.int := 4;
   Context_Failed : constant C.int := 5;
   Context_Ended  : constant C.int := 6;
   Operation_Running : constant C.int := 0;

   --  pa_server_info starts with four pointers and the default sample format.
   --  The following pointer names the current default sink even when enumeration order is unchanged.
   type Server_Prefix is record
      User, Host, Version, Server : System.Address;
      Spec : Sample_Spec;
      Sink : C.Strings.chars_ptr;
   end record with Convention => C;
   type Server_Access is access all Server_Prefix;
   function As_Server is new Ada.Unchecked_Conversion (System.Address, Server_Access);

   procedure On_Server (Context, Info, User : System.Address) with Convention => C;
   procedure On_Server (Context, Info, User : System.Address) is
   begin
      if Info /= System.Null_Address then
         On_Sink (Context, As_Server (Info).Sink'Address, 0, User);
      end if;
      On_Sink (Context, System.Null_Address, 1, User);
   exception
      when others => To_Lookup (User).Failed := True;
   end On_Server;

   function Query (Only_Default : Boolean) return String_Vectors.Vector is
      Answer  : aliased Lookup;
      Main    : System.Address;
      Context : System.Address := System.Null_Address;
      Text    : C.Strings.chars_ptr := C.Strings.New_String ("Hostkit");
      Tries   : Natural := 250;
   begin
      Library.Ensure;
      if not Library.Found or else not Introspects or else (Only_Default and then Get_Server = null) then
         C.Strings.Free (Text);
         return String_Vectors.Empty_Vector;
      end if;
      Main := Mainloop_New.all;
      if Main /= System.Null_Address then
         Context := Context_New (Mainloop_Api (Main), Text);
      end if;
      if Context /= System.Null_Address
        and then Context_Connect (Context, C.Strings.Null_Ptr, 0, System.Null_Address) >= 0
      then
         while Tries > 0 and then Context_State (Context) not in Context_Ready | Context_Failed | Context_Ended loop
            if Mainloop_Iterate (Main, 0, System.Null_Address) < 0 then
               exit;
            end if;
            delay 0.001;
            Tries := Tries - 1;
         end loop;
         if Context_State (Context) = Context_Ready then
            declare
               Operation : constant System.Address :=
                 (if Only_Default then Get_Server (Context, On_Server'Access, Answer'Address)
                  else Get_Sinks (Context, On_Sink'Access, Answer'Address));
            begin
               if Operation /= System.Null_Address then
                  while Tries > 0 and then not Answer.Finished and then not Answer.Failed
                    and then Operation_State (Operation) = Operation_Running
                  loop
                     exit when Mainloop_Iterate (Main, 0, System.Null_Address) < 0;
                     delay 0.001;
                     Tries := Tries - 1;
                  end loop;
                  Operation_Release (Operation);
               end if;
            end;
         end if;
         Context_Disconnect (Context);
      end if;
      if Context /= System.Null_Address then
         Context_Release (Context);
      end if;
      if Main /= System.Null_Address then
         Mainloop_Free (Main);
      end if;
      C.Strings.Free (Text);
      if Answer.Finished and then not Answer.Failed then
         return Answer.Names;
      end if;
      return String_Vectors.Empty_Vector;
   end Query;

   function Devices return String_Vectors.Vector is (Query (False));

   function Default_Device return String is
      Names : constant String_Vectors.Vector := Query (True);
   begin
      return (if Names.Is_Empty then "" else To_String (Names.First_Element));
   end Default_Device;

   procedure Open
     (Item     : in out Device;
      Rate     : Sample_Rate;
      Channels : Channel_Count;
      Name     : String;
      Result   : out Outcome;
      Reason   : out Unbounded_String;
      Device_Id : String := "")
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
      Sink       : C.Strings.chars_ptr := C.Strings.Null_Ptr;
      Opened     : System.Address;
   begin
      Close (Item);
      Result := Done;
      Reason := Null_Unbounded_String;
      if Device_Id'Length > 255 or else (for some Ch of Device_Id => Ch < ' ') then
         Result := Refused;
         Reason := To_Unbounded_String ("invalid sink name");
      elsif not Is_Supported then
         Result := Unsupported;
         Reason := To_Unbounded_String ("libpulse-simple is not installed");
      elsif Device_Id /= "" and then not Devices.Contains (To_Unbounded_String (Device_Id)) then
         --  PipeWire can redirect a nonexistent name to the default output.
         Result := Refused;
         Reason := To_Unbounded_String ("output sink not found");
      else
         if Device_Id /= "" then
            Sink := C.Strings.New_String (Device_Id);
         end if;
         Opened := Simple_New
           (C.Strings.Null_Ptr, Program, Playback_Direction, Sink, Stream, Spec'Access,
            System.Null_Address, Attributes'Access, Error'Access);
         if Opened = System.Null_Address then
            Result := Refused;
            Reason := To_Unbounded_String (Server_Reason (Error));
         else
            Item.Stream := To_Address (new State'(Stream => Opened, Rate => Rate, Channels => Channels, others => <>));
         end if;
      end if;
      C.Strings.Free (Sink);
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
