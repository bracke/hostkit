--  macOS: sound out through AudioToolbox's audio queues, the framework opened
--  by name at the first Open, never linked.
--
--  An output queue is made for the caller's rate and channels of signed
--  sixteen-bit samples, packed and little-endian -- Core Audio converts to
--  whatever the default output plays -- with six buffers of a fiftieth of a
--  second. Write copies into a free buffer, queues it, and starts the queue
--  at the first. With no run loop given, the queue calls back on a thread of
--  its own each time it has played a buffer. That thread is none of the Ada
--  run time's, so the callback does nothing but mark the buffer free and add
--  its frames to a count: no protected object, no allocation, no exception.
--  The buffer flags and the count are atomic; the count is written by the
--  callback only, and Write waits for a free buffer a few milliseconds at a
--  time, giving up after three seconds with none coming free.
--
--  Played is that count: it moves a fiftieth of a second at a time, when a
--  buffer comes back. Flush disposes of the queue at once (AudioQueueDispose
--  with immediate set, which returns once the queue is gone), keeps what was
--  heard, and the next Write makes a new queue: that drops what was queued
--  without depending on which callbacks a reset makes.
--
--  The structures passed are AudioStreamBasicDescription (forty bytes) and
--  the queue's AudioQueueBuffer, of which mAudioData (offset 8) is read and
--  mAudioDataByteSize (offset 16) written and read.
with Ada.Unchecked_Conversion;
with Ada.Unchecked_Deallocation;
with Interfaces.C.Strings;
with System.Storage_Elements;

package body Hostkit.Audio_Output is

   package C renames Interfaces.C;
   package SE renames System.Storage_Elements;

   use Ada.Strings.Unbounded;
   use type System.Address;
   use type Interfaces.Unsigned_32;
   use type Interfaces.Unsigned_64;
   use type Interfaces.Integer_32;
   use type Ada.Streams.Stream_Element_Offset;
   use type SE.Integer_Address;

   RTLD_NOW : constant C.int := 2;

   function dlopen (Name : C.Strings.chars_ptr; Flags : C.int) return System.Address
     with Import, Convention => C, External_Name => "dlopen";

   function dlsym (Handle : System.Address; Name : C.Strings.chars_ptr) return System.Address
     with Import, Convention => C, External_Name => "dlsym";

   type Stream_Description is record
      Sample_Rate       : Interfaces.IEEE_Float_64 := 8_000.0;
      Format_Id         : Interfaces.Unsigned_32 := 16#6C70_636D#;  --  'lpcm'
      Format_Flags      : Interfaces.Unsigned_32 := 4 + 8;          --  signed integer, packed
      Bytes_Per_Packet  : Interfaces.Unsigned_32 := 2;
      Frames_Per_Packet : Interfaces.Unsigned_32 := 1;
      Bytes_Per_Frame   : Interfaces.Unsigned_32 := 2;
      Channel_Count     : Interfaces.Unsigned_32 := 1;
      Bits              : Interfaces.Unsigned_32 := 16;
      Reserved          : Interfaces.Unsigned_32 := 0;
   end record
     with Convention => C;

   Buffers : constant := 6;

   type Buffer_List is array (1 .. Buffers) of System.Address;
   type Busy_List is array (1 .. Buffers) of Boolean with Atomic_Components;

   --  A queue's state, on the heap: the callback is given its address.
   type State is record
      Sink       : Unbounded_String;
      Queue      : aliased System.Address := System.Null_Address;
      Held       : Buffer_List := [others => System.Null_Address];
      Busy       : Busy_List := [others => False];
      Started    : Boolean := False;
      Rate       : Positive := 8_000;
      Channels   : Positive := 1;
      Room       : Interfaces.Unsigned_32 := 0;
      --  Frames the queue has handed back; written by the callback only.
      Completed  : Frame_Count := 0 with Atomic;
      --  Frames heard on queues disposed of before this one.
      Before     : Frame_Count := 0;
      Sent       : Frame_Count := 0;
      Last       : Frame_Count := 0;
   end record;

   type State_Access is access all State;
   procedure Free is new Ada.Unchecked_Deallocation (State, State_Access);
   function To_State is new Ada.Unchecked_Conversion (System.Address, State_Access);

   type Output_Callback is access procedure (User, Queue, Buffer : System.Address)
     with Convention => C;

   type New_Output_Function is access function
     (Format : access constant Stream_Description; Callback : Output_Callback; User : System.Address;
      Run_Loop, Mode : System.Address; Flags : Interfaces.Unsigned_32; Queue : access System.Address)
      return Interfaces.Integer_32
     with Convention => C;
   type Allocate_Function is access function
     (Queue : System.Address; Size : Interfaces.Unsigned_32; Buffer : access System.Address)
      return Interfaces.Integer_32
     with Convention => C;
   type Enqueue_Function is access function
     (Queue, Buffer : System.Address; Count : Interfaces.Unsigned_32; Descriptions : System.Address)
      return Interfaces.Integer_32
     with Convention => C;
   type Start_Function is access function (Queue, Time : System.Address) return Interfaces.Integer_32
     with Convention => C;
   type Dispose_Function is access function (Queue : System.Address; Immediate : Interfaces.Unsigned_8)
      return Interfaces.Integer_32
     with Convention => C;

   function To_New_Output is new Ada.Unchecked_Conversion (System.Address, New_Output_Function);
   function To_Allocate is new Ada.Unchecked_Conversion (System.Address, Allocate_Function);
   function To_Enqueue is new Ada.Unchecked_Conversion (System.Address, Enqueue_Function);
   function To_Start is new Ada.Unchecked_Conversion (System.Address, Start_Function);
   function To_Dispose is new Ada.Unchecked_Conversion (System.Address, Dispose_Function);

   New_Output : New_Output_Function;
   Allocate   : Allocate_Function;
   Enqueue    : Enqueue_Function;
   Start      : Start_Function;
   Dispose    : Dispose_Function;

   protected Library is
      procedure Ensure;
      function Found return Boolean;
   private
      Tried, Ready : Boolean := False;
   end Library;

   protected body Library is
      procedure Ensure is
         function Symbol (Handle : System.Address; Name : String) return System.Address;

         function Symbol (Handle : System.Address; Name : String) return System.Address is
            Text   : C.Strings.chars_ptr := C.Strings.New_String (Name);
            Result : constant System.Address := dlsym (Handle, Text);
         begin
            C.Strings.Free (Text);
            return Result;
         end Symbol;

         Path   : C.Strings.chars_ptr;
         Handle : System.Address;
      begin
         if Tried then
            return;
         end if;
         Tried := True;
         Path := C.Strings.New_String ("/System/Library/Frameworks/AudioToolbox.framework/AudioToolbox");
         Handle := dlopen (Path, RTLD_NOW);
         C.Strings.Free (Path);
         if Handle = System.Null_Address then
            return;
         end if;
         declare
            Found : constant array (1 .. 5) of System.Address :=
              [Symbol (Handle, "AudioQueueNewOutput"), Symbol (Handle, "AudioQueueAllocateBuffer"),
               Symbol (Handle, "AudioQueueEnqueueBuffer"), Symbol (Handle, "AudioQueueStart"),
               Symbol (Handle, "AudioQueueDispose")];
         begin
            if (for some A of Found => A = System.Null_Address) then
               return;
            end if;
            New_Output := To_New_Output (Found (1));
            Allocate := To_Allocate (Found (2));
            Enqueue := To_Enqueue (Found (3));
            Start := To_Start (Found (4));
            Dispose := To_Dispose (Found (5));
            Ready := True;
         end;
      end Ensure;

      function Found return Boolean is (Ready);
   end Library;

   --  The queue's own thread, a buffer played: its frames counted, the
   --  buffer marked free. Nothing of the Ada run time is touched.
   procedure On_Played (User, Queue, Buffer : System.Address)
     with Convention => C;

   procedure On_Played (User, Queue, Buffer : System.Address) is
      pragma Unreferenced (Queue);
      Held : constant State_Access := To_State (User);
      Size : Interfaces.Unsigned_32
        with Import, Address => SE.To_Address (SE.To_Integer (Buffer) + 16);
   begin
      for I in Held.Held'Range loop
         if Held.Held (I) = Buffer then
            Held.Completed := Held.Completed + Frame_Count (Size) / Frame_Count (Held.Channels * 2);
            Held.Busy (I) := False;
         end if;
      end loop;
   end On_Played;

   --  Core Audio enumerates transient object numbers. Persist the device UID instead.
   subtype U32 is Interfaces.Unsigned_32;
   type Property is record
      Selector, Scope, Element : U32;
   end record with Convention => C;
   Global : constant U32 := 16#676C6F62#;
   function Read_Value
     (Id : U32; Key : access constant Property; Qualifier_Size : U32; Qualifier : System.Address;
      Size : access U32; Data : System.Address) return Interfaces.Integer_32
     with Import, Convention => C, External_Name => "AudioObjectGetPropertyData";
   function Read_Size
     (Id : U32; Key : access constant Property; Qualifier_Size : U32; Qualifier : System.Address;
      Size : access U32) return Interfaces.Integer_32
     with Import, Convention => C, External_Name => "AudioObjectGetPropertyDataSize";
   function Set_Output
     (Queue : System.Address; Key : U32; Data : System.Address; Size : U32) return Interfaces.Integer_32
     with Import, Convention => C, External_Name => "AudioQueueSetProperty";
   function To_UTF8
     (Value : System.Address; Target : System.Address; Length : C.long; Encoding : U32) return Interfaces.Unsigned_8
     with Import, Convention => C, External_Name => "CFStringGetCString";
   procedure Release (Value : System.Address)
     with Import, Convention => C, External_Name => "CFRelease";

   --  'dev#', 'stm#' in output scope and 'uid '.
   function Enumerate (List : out String_Vectors.Vector; Queue : System.Address; Wanted : String;
                       Only_Default : Boolean := False)
                       return Interfaces.Integer_32 is
      use type Interfaces.Unsigned_8;
      --  Core Audio 'dOut' returns one object, using the same UID conversion as the complete list.
      Default_Output : aliased constant Property := (16#644F7574#, Global, 0);
      All_Devices : aliased constant Property := (16#64657623#, Global, 0);
      Outputs : aliased constant Property := (16#73746D23#, 16#6F757470#, 0);
      UID : aliased constant Property := (16#75696420#, Global, 0);
      Ids : array (1 .. 256) of U32 := [others => 0];
      Size : aliased U32 := Ids'Size / 8;
      Bytes : aliased U32 := 0;
      Value : aliased System.Address := System.Null_Address;
      Buffer : String (1 .. 1_024);
      Hex : constant String := "0123456789abcdef";
      function Identifier return String is
         Name : Unbounded_String := To_Unbounded_String ("core.");
      begin
         if To_UTF8 (Value, Buffer'Address, Buffer'Length, 16#08000100#) = 0 then
            return "";
         end if;
         for Ch of Buffer loop
            exit when Ch = ASCII.NUL;
            if Ch in 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '.' | '-' then
               Append (Name, Ch);
            else
               Append (Name, '_' & Hex (1 + Character'Pos (Ch) / 16) & Hex (1 + Character'Pos (Ch) mod 16));
            end if;
            if Length (Name) > 255 then
               return "";
            end if;
         end loop;
         return To_String (Name);
      end Identifier;
   begin
      List.Clear;
      if Only_Default then
         Size := 4;
         if Read_Value (1, Default_Output'Access, 0, System.Null_Address, Size'Access, Ids'Address) /= 0
           or else Size /= 4 or else Ids (1) = 0
         then
            return -1;
         end if;
      elsif Read_Value (1, All_Devices'Access, 0, System.Null_Address, Size'Access, Ids'Address) /= 0 then
         return -1;
      end if;
      for I in 1 .. Natural'Min (Ids'Length, Natural (Size / 4)) loop
         if Read_Size (Ids (I), Outputs'Access, 0, System.Null_Address, Bytes'Access) = 0 and then Bytes > 0 then
            Bytes := System.Address'Size / 8;
            Value := System.Null_Address;
            if Read_Value (Ids (I), UID'Access, 0, System.Null_Address, Bytes'Access, Value'Address) = 0
              and then Value /= System.Null_Address
            then
               declare
                  Name : constant String := Identifier;
                  Code : Interfaces.Integer_32;
               begin
                  if Name /= "" and then Name = Wanted then
                     Code := Set_Output (Queue, 16#61716364#, Value'Address, System.Address'Size / 8);
                     Release (Value);
                     return Code;
                  end if;
                  Release (Value);
                  if Name /= "" then
                     List.Append (To_Unbounded_String (Name));
                  end if;
               end;
            end if;
         end if;
         exit when List.Last_Index = 64;
      end loop;
      return (if Wanted = "" then 0 else -1);
   end Enumerate;

   function Default_Device return String is
      List : String_Vectors.Vector;
   begin
      if Enumerate (List, System.Null_Address, "", True) = 0 and then not List.Is_Empty then
         return To_String (List.First_Element);
      end if;
      return "";
   end Default_Device;

   function Devices return String_Vectors.Vector is
      List : String_Vectors.Vector;
   begin
      if Enumerate (List, System.Null_Address, "") /= 0 then
         List.Clear;
      end if;
      return List;
   end Devices;

   function Is_Supported return Boolean is
   begin
      Library.Ensure;
      return Library.Found;
   end Is_Supported;

   --  A new queue with its buffers, after Open or a Flush.
   function Make_Queue (Held : State_Access) return Interfaces.Integer_32;

   function Make_Queue (Held : State_Access) return Interfaces.Integer_32 is
      Frame  : constant Interfaces.Unsigned_32 := Interfaces.Unsigned_32 (Held.Channels * 2);
      Format : aliased constant Stream_Description :=
        (Sample_Rate => Interfaces.IEEE_Float_64 (Held.Rate), Bytes_Per_Packet => Frame,
         Bytes_Per_Frame => Frame, Channel_Count => Interfaces.Unsigned_32 (Held.Channels), others => <>);
      Code   : Interfaces.Integer_32;
   begin
      Held.Completed := 0;
      Held.Started := False;
      Held.Busy := [others => False];
      Code := New_Output (Format'Access, On_Played'Access, Held.all'Address, System.Null_Address,
                          System.Null_Address, 0, Held.Queue'Access);
      if Code /= 0 then
         Held.Queue := System.Null_Address;
         return Code;
      end if;
      if Length (Held.Sink) > 0 then
         declare
            List : String_Vectors.Vector;
         begin
            Code := Enumerate (List, Held.Queue, To_String (Held.Sink));
            if Code /= 0 then
               return Code;
            end if;
         end;
      end if;
      for I in Held.Held'Range loop
         declare
            Buffer : aliased System.Address := System.Null_Address;
         begin
            Code := Allocate (Held.Queue, Held.Room, Buffer'Access);
            Held.Held (I) := Buffer;
         end;
         exit when Code /= 0;
      end loop;
      return Code;
   end Make_Queue;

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
      Held : State_Access;
      Code : Interfaces.Integer_32;
   begin
      Close (Item);
      if Device_Id'Length > 255 then
         Result := Unsupported;
         Reason := To_Unbounded_String ("audio device ID too long");
         return;
      end if;
      Result := Done;
      Reason := Null_Unbounded_String;
      if not Is_Supported then
         Result := Unsupported;
         Reason := To_Unbounded_String ("AudioToolbox could not be opened");
         return;
      end if;
      Held := new State;
      Held.Sink := To_Unbounded_String (Device_Id);
      Held.Rate := Rate;
      Held.Channels := Channels;
      Held.Room := Interfaces.Unsigned_32 (Rate / 50 * Channels * 2);
      Code := Make_Queue (Held);
      Item.Stream := Held.all'Address;
      if Code /= 0 then
         Close (Item);
         Result := Refused;
         Reason := To_Unbounded_String ("the sound output would not open, status" & Code'Image);
      end if;
   end Open;

   --  A buffer not queued, waiting at most three seconds; 0 when none came free.
   function Free_Buffer (Held : State_Access) return Natural;

   function Free_Buffer (Held : State_Access) return Natural is
   begin
      for Wait in 1 .. 600 loop
         for I in Held.Busy'Range loop
            if not Held.Busy (I) then
               return I;
            end if;
         end loop;
         delay 0.005;
      end loop;
      return 0;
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
      Code  : Interfaces.Integer_32 := 0;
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
      if Held.Queue = System.Null_Address and then Data'Length > 0 then
         Code := Make_Queue (Held);
      end if;
      while Code = 0 and then From <= Data'Last loop
         declare
            I     : constant Natural := Free_Buffer (Held);
            Count : constant Ada.Streams.Stream_Element_Offset :=
              Ada.Streams.Stream_Element_Offset'Min
                (Data'Last - From + 1, Ada.Streams.Stream_Element_Offset (Held.Room));
         begin
            if I = 0 then
               Result := Failed;
               Reason := To_Unbounded_String ("the sound output took nothing for three seconds");
               return;
            end if;
            declare
               Buffer : constant System.Address := Held.Held (I);
               Space  : System.Address
                 with Import, Address => SE.To_Address (SE.To_Integer (Buffer) + 8);
               Size   : Interfaces.Unsigned_32
                 with Import, Address => SE.To_Address (SE.To_Integer (Buffer) + 16);
               Bytes  : Ada.Streams.Stream_Element_Array (1 .. Count)
                 with Import, Address => Space;
            begin
               Bytes := Data (From .. From + Count - 1);
               Size := Interfaces.Unsigned_32 (Count);
               Held.Busy (I) := True;
               Code := Enqueue (Held.Queue, Buffer, 0, System.Null_Address);
               if Code /= 0 then
                  Held.Busy (I) := False;
               else
                  Held.Sent := Held.Sent + Frame_Count (Count / Frame);
                  From := From + Count;
                  if not Held.Started then
                     Code := Start (Held.Queue, System.Null_Address);
                     Held.Started := Code = 0;
                  end if;
               end if;
            end;
         end;
      end loop;
      if Code /= 0 then
         Result := Failed;
         Reason := To_Unbounded_String ("the sound output refused a buffer, status" & Code'Image);
      end if;
   end Write;

   function Played (Item : Device) return Frame_Count is
      Held : constant State_Access := To_State (Item.Stream);
   begin
      if Held = null then
         return 0;
      end if;
      Held.Last := Frame_Count'Min (Held.Sent, Frame_Count'Max (Held.Last, Held.Before + Held.Completed));
      return Held.Last;
   end Played;

   function Written (Item : Device) return Frame_Count is
     (if Item.Stream = System.Null_Address then 0 else To_State (Item.Stream).Sent);

   procedure Flush (Item : in out Device) is
      Held    : constant State_Access := To_State (Item.Stream);
      Heard   : Frame_Count;
      Ignored : Interfaces.Integer_32;
   begin
      if Held = null then
         return;
      end if;
      Heard := Played (Item);
      if Held.Queue /= System.Null_Address then
         Ignored := Dispose (Held.Queue, 1);
         Held.Queue := System.Null_Address;
      end if;
      Held.Completed := 0;
      Held.Busy := [others => False];
      Held.Before := Heard;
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
      --  Six buffers of a fiftieth of a second, and three seconds more.
      for Wait in 1 .. 624 loop
         if (for all B of Held.Busy => not B) then
            Held.Last := Held.Sent;
            Result := Done;
            return;
         end if;
         delay 0.005;
      end loop;
   end Drain;

   procedure Close (Item : in out Device) is
      Held    : State_Access := To_State (Item.Stream);
      Ignored : Interfaces.Integer_32;
   begin
      if Held = null then
         return;
      end if;
      if Held.Queue /= System.Null_Address then
         Ignored := Dispose (Held.Queue, 1);
      end if;
      Free (Held);
      Item.Stream := System.Null_Address;
   end Close;

   function Is_Open (Item : Device) return Boolean is (Item.Stream /= System.Null_Address);

end Hostkit.Audio_Output;
