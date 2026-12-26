
with Hostkit.Win32;
with Hostkit.Windows_Paths;
with Interfaces.C;

with System.Storage_Elements;
with System;

package body Hostkit.Descriptors is

   use Hostkit.Win32;
   use type Interfaces.C.int;
   use type Interfaces.C.unsigned_long;
   use type Interfaces.Unsigned_64;
   use type Interfaces.Unsigned_8;
   use type Ada.Streams.Stream_Element_Offset;
   use type System.Address;

   subtype C_DWord is Interfaces.C.unsigned_long;
   subtype C_I64 is Interfaces.C.long_long;
   subtype Identity_Field is Hostkit.File_Identities.Identity_Field;

   type Identifier_Array is
     array (Natural range 0 .. 15) of Interfaces.Unsigned_8
     with Convention => C;
   type File_Id_Info is record
      Volume_Serial : Identity_Field := 0;
      Identifier    : Identifier_Array := [others => 0];
   end record
     with Convention => C;

   --  A Descriptor here holds a HANDLE, not a C-runtime file descriptor. The
   --  small integer GNAT.OS_Lib calls a descriptor is an index into whichever
   --  C runtime allocated it, and passing that number to CreateProcess does
   --  nothing at all. The kernel object is the handle, and that is what a child
   --  can be given.
   --
   --  INVALID_HANDLE_VALUE is -1, which is also this package's Invalid, so the
   --  two coincide and no translation is needed for the common failure.

   Std_Input_Handle  : constant C_DWord := 16#FFFF_FFF6#;  --  (DWORD) -10
   Std_Output_Handle : constant C_DWord := 16#FFFF_FFF5#;  --  (DWORD) -11
   Std_Error_Handle  : constant C_DWord := 16#FFFF_FFF4#;  --  (DWORD) -12

   Handle_Flag_Inherit : constant C_DWord := 1;

   Create_Always     : constant C_DWord := 2;
   Open_Always       : constant C_DWord := 4;

   --  FILE_APPEND_DATA (Hostkit.Win32) without FILE_WRITE_DATA is how Windows
   --  expresses what O_APPEND means on POSIX: the write goes to the end
   --  atomically, rather than the caller seeking and then writing, which two
   --  processes appending to one log would interleave wrongly.

   File_Type_Disk : constant C_DWord := 1;
   File_Type_Char : constant C_DWord := 2;
   File_Type_Pipe : constant C_DWord := 3;

   Error_Broken_Pipe : constant C_DWord := 109;
   Error_No_Data     : constant C_DWord := 232;

   --  SECURITY_ATTRIBUTES, needed only to say whether a pipe's handles are
   --  inheritable at creation.
   type Security_Attributes is record
      Length             : C_DWord := 0;
      Security_Descriptor : System.Address := System.Null_Address;
      Inherit_Handle     : Interfaces.C.int := 0;
   end record
     with Convention => C;

   function Create_Pipe_Native
     (Read_Handle  : access System.Address;
      Write_Handle : access System.Address;
      Attributes   : access Security_Attributes;
      Size         : C_DWord) return Interfaces.C.int
     with Import => True, Convention => Stdcall, External_Name => "CreatePipe";

   function Duplicate_Handle
     (Source_Process : System.Address;
      Source         : System.Address;
      Target_Process : System.Address;
      Target         : access System.Address;
      Access_Wanted  : C_DWord;
      Inherit        : Interfaces.C.int;
      Options        : C_DWord) return Interfaces.C.int
     with Import => True, Convention => Stdcall, External_Name => "DuplicateHandle";

   Duplicate_Same_Access : constant C_DWord := 2;

   --  The C runtime's own side of a standard stream.
   --
   --  Windows keeps two things where POSIX keeps one: the standard *handle*,
   --  which a child is given and a later GetStdHandle finds, and the runtime
   --  *descriptor*, which is where this program's own writes go. Moving a
   --  stream means moving both, and these three are the second half.
   function Open_Osfhandle
     (Handle : System.Address; Flags : Interfaces.C.int)
      return Interfaces.C.int
     with Import => True, Convention => C, External_Name => "_open_osfhandle";

   function Duplicate_Descriptor
     (From : Interfaces.C.int; Onto : Interfaces.C.int) return Interfaces.C.int
     with Import => True, Convention => C, External_Name => "_dup2";

   function Close_Descriptor (Item : Interfaces.C.int) return Interfaces.C.int
     with Import => True, Convention => C, External_Name => "_close";

   --  Everything the runtime is holding goes where it was written for, before
   --  the stream underneath it moves.
   function Flush_Runtime return Interfaces.C.int
     with Import => True, Convention => C, External_Name => "_flushall";

   function Set_Handle_Information
     (Handle : System.Address;
      Mask   : C_DWord;
      Flags  : C_DWord) return Interfaces.C.int
     with Import => True, Convention => Stdcall, External_Name => "SetHandleInformation";

   function Set_Std_Handle (Which : C_DWord; Handle : System.Address) return Interfaces.C.int
     with Import => True, Convention => Stdcall, External_Name => "SetStdHandle";

   function Set_File_Pointer
     (Handle       : System.Address;
      Distance     : C_I64;
      New_Position : System.Address;
      Method       : C_DWord) return Interfaces.C.int
     with Import => True, Convention => Stdcall, External_Name => "SetFilePointerEx";

   function Wide (Value : String) return Wide_String renames Hostkit.Windows_Paths.Native;

   function To_Handle (Item : Descriptor) return System.Address
   is (System.Storage_Elements.To_Address
         (System.Storage_Elements.Integer_Address (Item)));

   function To_Descriptor (Handle : System.Address) return Descriptor;

   -------------------
   -- To_Descriptor --
   -------------------

   function To_Descriptor (Handle : System.Address) return Descriptor is
   begin
      if Handle = Invalid_Handle_Value or else Handle = System.Null_Address then
         return Invalid;
      end if;

      return Descriptor
        (System.Storage_Elements.To_Integer (Handle));
   end To_Descriptor;

   --------------
   -- Is_Valid --
   --------------

   function Is_Valid (Item : Descriptor) return Boolean is
   begin
      return Item /= Invalid;
   end Is_Valid;

   -----------------
   -- Create_Pipe --
   -----------------

   function Create_Pipe (Ends : out Pipe_Ends) return Boolean is
      Read_Handle  : aliased System.Address := System.Null_Address;
      Write_Handle : aliased System.Address := System.Null_Address;
      Attributes   : aliased Security_Attributes;
   begin
      Ends := (Read_End => Invalid, Write_End => Invalid);

      --  Created non-inheritable, as on POSIX, so a caller has to open that
      --  door deliberately and per child. Windows makes this the easy case:
      --  bInheritHandle false here, and SetHandleInformation for the one end
      --  that should travel.
      Attributes.Length := C_DWord (Security_Attributes'Size / 8);
      Attributes.Inherit_Handle := 0;

      if Create_Pipe_Native
           (Read_Handle'Access, Write_Handle'Access, Attributes'Access, 0) = 0
      then
         return False;
      end if;

      Ends.Read_End  := To_Descriptor (Read_Handle);
      Ends.Write_End := To_Descriptor (Write_Handle);

      return Is_Valid (Ends.Read_End) and then Is_Valid (Ends.Write_End);
   end Create_Pipe;

   -----------
   -- Close --
   -----------

   procedure Close (Item : in out Descriptor) is
      Ignored : Interfaces.C.int;
   begin
      if Item = Invalid then
         return;
      end if;

      Ignored := Close_Handle (To_Handle (Item));
      Item := Invalid;
   end Close;

   function Close (Item : in out Descriptor) return Boolean is
      Result : Interfaces.C.int;
   begin
      if Item = Invalid then
         return True;
      end if;

      --  CloseHandle answers nonzero on success. Buffered data has already
      --  gone to the system by then, so a failure here is a handle the host
      --  did not recognise rather than a lost write; it is reported anyway.
      Result := Close_Handle (To_Handle (Item));
      Item := Invalid;
      return Result /= 0;
   end Close;

   ---------------
   -- Duplicate --
   ---------------

   function Duplicate (Item : Descriptor) return Descriptor is
      Copy : aliased System.Address := System.Null_Address;
   begin
      if Item = Invalid then
         return Invalid;
      end if;

      if Duplicate_Handle
           (Get_Current_Process, To_Handle (Item), Get_Current_Process,
            Copy'Access, 0, 0, Duplicate_Same_Access) = 0
      then
         return Invalid;
      end if;

      return To_Descriptor (Copy);
   end Duplicate;

   ---------------------
   -- Set_Inheritable --
   ---------------------

   function Set_Inheritable (Item : Descriptor; Inheritable : Boolean) return Boolean is
   begin
      if Item = Invalid then
         return False;
      end if;

      --  Windows states the question the same way round as this package does,
      --  unlike POSIX, whose FD_CLOEXEC is its inverse.
      return Set_Handle_Information
               (To_Handle (Item),
                Handle_Flag_Inherit,
                (if Inheritable then Handle_Flag_Inherit else 0)) /= 0;
   end Set_Inheritable;

   ----------------------
   -- Set_Non_Blocking --
   ----------------------

   function Set_Non_Blocking (Item : Descriptor; Non_Blocking : Boolean) return Boolean is
      pragma Unreferenced (Item, Non_Blocking);
   begin
      --  An anonymous pipe on Windows has no non-blocking mode. Overlapped I/O
      --  is the host's answer, and it is a different shape of API rather than a
      --  flag on this one -- so this refuses instead of appearing to succeed
      --  and then blocking anyway, which is the worse of the two failures.
      --
      --  A caller that must not block asks Hostkit.Process.Wait_FD first, which
      --  on this host looks at whether the pipe has bytes waiting.
      return False;
   end Set_Non_Blocking;

   -----------------------
   -- Wait_For_Readable --
   -----------------------

   --  Asked of the thing directly, because this host cannot poll: poll and
   --  select are for sockets here.
   --
   --  Two things, and the difference matters. A pipe answers PeekNamedPipe,
   --  which says how many bytes are waiting without taking them. A *console*
   --  does not answer it at all -- and saying "ready" because the question was
   --  refused is what made a caller's next read block for ever on a console
   --  with nothing typed at it. A console is asked with PeekConsoleInput
   --  instead, and only a key going down with a character on it counts:
   --  releasing a key, moving a mouse and resizing a window are all events,
   --  and a read waits through every one of them.
   function Wait_For_Readable
     (Item : Descriptor; Timeout_Ms : Integer) return Wait_Outcome
   is
      use type Interfaces.C.unsigned_short;

      --  An input record is 20 bytes on this host: a two-byte event type, two
      --  bytes of padding, and a union whose largest member is the key event.
      --  Only the type and, for a key, whether it went down and what character
      --  it carried are read here, so the rest is left as bytes.
      type Input_Record is record
         Event      : Interfaces.C.unsigned_short := 0;
         Padding    : Interfaces.C.unsigned_short := 0;
         Key_Down   : Interfaces.C.int := 0;
         Repeats    : Interfaces.C.unsigned_short := 0;
         Virtual_Key : Interfaces.C.unsigned_short := 0;
         Scan_Code  : Interfaces.C.unsigned_short := 0;
         Character_Value : Interfaces.C.unsigned_short := 0;
         Control_State : C_DWord := 0;
      end record
        with Convention => C;

      Key_Event : constant Interfaces.C.unsigned_short := 1;

      function Peek_Console_Input
        (Console : System.Address;
         Records : System.Address;
         Wanted  : C_DWord;
         Read    : access C_DWord) return Interfaces.C.int
        with Import => True, Convention => Stdcall,
             External_Name => "PeekConsoleInputW";

      Available : aliased C_DWord := 0;
      Waited    : Integer := 0;

      Console_Mode : aliased C_DWord := 0;

      --  Ten milliseconds between asks. Short enough that a caller waiting
      --  fifty does not overshoot by much, long enough not to spin a core.
      Slice : constant Integer := 10;
   begin
      if Item = Invalid then
         return Wait_Failed;
      end if;

      --  A console is not a pipe, and the two are told apart by asking the one
      --  question only a console answers.
      if Get_Console_Mode (To_Handle (Item), Console_Mode'Access) /= 0 then
         loop
            declare
               Waiting : aliased array (1 .. 32) of Input_Record :=
                 [others => <>];
               Taken   : aliased C_DWord := 0;
            begin
               if Peek_Console_Input
                    (To_Handle (Item), Waiting'Address, 32, Taken'Access) = 0
               then
                  --  A console that will not answer. Ready is the safe reply
                  --  here for the same reason it is for a pipe that has gone:
                  --  the caller's read returns rather than waits.
                  return Wait_Ready;
               end if;

               for Index in 1 .. Natural (Taken) loop
                  if Waiting (Index).Event = Key_Event
                    and then Waiting (Index).Key_Down /= 0
                    and then Waiting (Index).Character_Value /= 0
                  then
                     return Wait_Ready;
                  end if;
               end loop;
            end;

            exit when Timeout_Ms >= 0 and then Waited >= Timeout_Ms;

            Sleep (C_DWord (Slice));
            Waited := Waited + Slice;
         end loop;

         return Wait_Timed_Out;
      end if;

      loop
         Available := 0;

         if Peek_Named_Pipe
              (To_Handle (Item), System.Null_Address, 0, null,
               Available'Access, null) = 0
         then
            --  The pipe is gone, which is a readable event rather than a wait
            --  error: the caller's next read returns end-of-file at once. It
            --  is also what a handle that is not a pipe answers, and a caller
            --  told "not ready" about one of those would wait out its whole
            --  deadline for no reason.
            return Wait_Ready;
         end if;

         if Available > 0 then
            return Wait_Ready;
         end if;

         exit when Timeout_Ms >= 0 and then Waited >= Timeout_Ms;

         Sleep (C_DWord (Slice));
         Waited := Waited + Slice;
      end loop;

      return Wait_Timed_Out;
   end Wait_For_Readable;

   ----------
   -- Read --
   ----------

   function Read
     (Item : Descriptor;
      Into : out Ada.Streams.Stream_Element_Array;
      Last : out Ada.Streams.Stream_Element_Offset) return Transfer_Outcome
   is
      Got : aliased C_DWord := 0;
   begin
      Into := [others => 0];
      Last := Into'First - 1;

      if Item = Invalid then
         return Transfer_Error;
      end if;

      if Into'Length = 0 then
         return Transfer_Ok;
      end if;

      if Read_File (To_Handle (Item), Into'Address, C_DWord (Into'Length),
                    Got'Access, System.Null_Address) = 0
      then
         declare
            Code : constant C_DWord := Get_Last_Error;
         begin
            --  A closed write end is ERROR_BROKEN_PIPE here rather than a zero
            --  byte read. Reported as end-of-file, because that is what it
            --  means and what every caller of this package is written against.
            if Code = Error_Broken_Pipe or else Code = Error_No_Data then
               return Transfer_End_Of_File;
            end if;

            return Transfer_Error;
         end;
      end if;

      if Got = 0 then
         return Transfer_End_Of_File;
      end if;

      Last := Into'First + Ada.Streams.Stream_Element_Offset (Got) - 1;
      return Transfer_Ok;
   end Read;

   -----------
   -- Write --
   -----------

   function Write
     (Item : Descriptor;
      From : Ada.Streams.Stream_Element_Array;
      Last : out Ada.Streams.Stream_Element_Offset) return Transfer_Outcome
   is
      Put : aliased C_DWord := 0;
   begin
      Last := From'First - 1;

      if Item = Invalid then
         return Transfer_Error;
      end if;

      if From'Length = 0 then
         return Transfer_Ok;
      end if;

      if Write_File (To_Handle (Item), From'Address, C_DWord (From'Length),
                     Put'Access, System.Null_Address) = 0
      then
         declare
            Code : constant C_DWord := Get_Last_Error;
         begin
            --  The reader is gone. Windows has no SIGPIPE to have to disarm
            --  first, so this arrives as an ordinary error and the caller sees
            --  the same outcome it would on POSIX.
            if Code = Error_Broken_Pipe or else Code = Error_No_Data then
               return Transfer_Broken_Pipe;
            end if;

            return Transfer_Error;
         end;
      end if;

      Last := From'First + Ada.Streams.Stream_Element_Offset (Put) - 1;
      return Transfer_Ok;
   end Write;

   --------------------
   -- Standard_Input --
   --------------------

   function Standard_Input return Descriptor is
   begin
      return To_Descriptor (Get_Std_Handle (Std_Input_Handle));
   end Standard_Input;

   ---------------------
   -- Standard_Output --
   ---------------------

   function Standard_Output return Descriptor is
   begin
      return To_Descriptor (Get_Std_Handle (Std_Output_Handle));
   end Standard_Output;

   --------------------
   -- Standard_Error --
   --------------------

   function Standard_Error return Descriptor is
   begin
      return To_Descriptor (Get_Std_Handle (Std_Error_Handle));
   end Standard_Error;

   ---------------
   -- Open_File --
   ---------------

   function Open_File
     (Path : String;
      Mode : Open_Mode;
      Item : out Descriptor) return Boolean
   is
      Wide_Path   : aliased Wide_String := Wide (Path);
      Access_Mode : C_DWord;
      Disposition : C_DWord;
      Handle      : System.Address;
      Attributes  : aliased Security_Attributes;
      --  POSIX lets a file be renamed over or removed while a reader holds it, and an atomic
      --  write ends with exactly that rename. Windows allows it only to the holders of a
      --  handle opened with FILE_SHARE_DELETE, so read opens share delete as well; without
      --  it, replacing a file some reader had open failed with a sharing violation.
      Share       : C_DWord := File_Share_Read + File_Share_Write;
   begin
      Item := Invalid;
      Attributes.Length := C_DWord (Security_Attributes'Size / 8);
      Attributes.Inherit_Handle := 0;

      case Mode is
         when Open_Read | Open_Read_For_Following =>
            Access_Mode := Generic_Read;
            Disposition := Open_Existing;
            Share := Share + File_Share_Delete;
         when Open_Read_Non_Blocking =>
            --  Synchronous Windows handles cannot provide the contract this
            --  mode promises.  Refuse it rather than silently returning a
            --  descriptor whose reads may wait forever.
            return False;
         when Open_Write_Truncate =>
            Access_Mode := Generic_Write;
            Disposition := Create_Always;
         when Open_Write_Append =>
            --  FILE_APPEND_DATA alone, deliberately: with GENERIC_WRITE as well
            --  the append becomes an ordinary write at the current position,
            --  and two processes appending to one file would overwrite each
            --  other rather than interleave.
            Access_Mode := File_Append_Data;
            Disposition := Open_Always;
         when Open_Write_Exclusive =>
            Access_Mode := Generic_Write;
            Disposition := Create_New;
         when Open_Read_Write =>
            Access_Mode := Generic_Read + Generic_Write;
            Disposition := Open_Existing;
      end case;

      Handle := Create_File
        (Wide_Path'Address, Access_Mode, Share,
         Attributes'Address, Disposition, File_Attribute_Normal,
         System.Null_Address);

      Item := To_Descriptor (Handle);
      return Is_Valid (Item);
   end Open_File;

   function Identity_Of
     (Item : Descriptor) return Hostkit.File_Identities.Entry_Identity
   is
      Item_Info : aliased By_Handle_File_Information;
      Id        : aliased File_Id_Info;
      Number    : Identity_Field;

      function Identifier_Part (First : Natural) return Identity_Field is
         Result : Identity_Field := 0;
      begin
         for Offset in 0 .. 7 loop
            Result := Result
              + Identity_Field (Id.Identifier (First + Offset)) * 2 ** (Offset * 8);
         end loop;
         return Result;
      end Identifier_Part;

      function Valid_Identifier return Boolean is
         Nonzero      : Boolean := False;
         Not_All_Ones : Boolean := False;
      begin
         for Byte of Id.Identifier loop
            Nonzero := Nonzero or else Byte /= 0;
            Not_All_Ones :=
              Not_All_Ones or else Byte /= Interfaces.Unsigned_8'Last;
         end loop;
         return Nonzero and Not_All_Ones;
      end Valid_Identifier;
   begin
      if not Is_Valid (Item)
        or else Get_File_Information (To_Handle (Item), Item_Info'Access) = 0
      then
         return (others => <>);
      end if;

      if Get_File_Information_Ex
        (To_Handle (Item), File_Id_Info_Class, Id'Address,
         C_DWord (File_Id_Info'Size / 8)) /= 0
        and then Valid_Identifier
      then
         return
           (Available       => True,
            Volume          => Id.Volume_Serial,
            File_Number     => Identifier_Part (0),
            Generation_High => Identifier_Part (8),
            Generation_Low  => 0);
      end if;

      Number := Identity_Field (Item_Info.File_Index_High) * 2 ** 32
        + Identity_Field (Item_Info.File_Index_Low);
      if Number = 0 or else Number = Identity_Field'Last then
         return (others => <>);
      end if;
      return
        (Available       => True,
         Volume          => Identity_Field (Item_Info.Volume_Serial),
         File_Number     => Number,
         Generation_High => 0,
         Generation_Low  => 0);
   exception
      when others =>
         return (others => <>);
   end Identity_Of;

   function Positioning_Of (Item : Descriptor) return Positioning_Kind is
   begin
      if not Is_Valid (Item) then
         return Positioning_Unknown;
      end if;
      return
        (case Get_File_Type (To_Handle (Item)) is
            when File_Type_Disk => Positioning_Seekable,
            when File_Type_Char | File_Type_Pipe => Positioning_Sequential,
            when others => Positioning_Unknown);
   exception
      when others =>
         return Positioning_Unknown;
   end Positioning_Of;

   function Advance
     (Item  : Descriptor;
      Count : Long_Long_Integer) return Advance_Outcome
   is
      File_Current          : constant C_DWord := 1;
      Error_Invalid_Function : constant C_DWord := 1;
   begin
      if not Is_Valid (Item) or else Count < 0 then
         return Advance_Failed;
      elsif Set_File_Pointer
        (To_Handle (Item), C_I64 (Count), System.Null_Address, File_Current) /= 0
      then
         return Advance_Complete;
      elsif Get_Last_Error = Error_Invalid_Function then
         return Advance_Not_Seekable;
      else
         return Advance_Failed;
      end if;
   exception
      when others =>
         return Advance_Failed;
   end Advance;

   function Set_Position
     (Item     : Descriptor;
      Position : Long_Long_Integer) return Boolean
   is
      File_Begin : constant C_DWord := 0;
   begin
      return Is_Valid (Item)
        and then Position >= 0
        and then Set_File_Pointer
          (To_Handle (Item), C_I64 (Position), System.Null_Address,
           File_Begin) /= 0;
   exception
      when others =>
         return False;
   end Set_Position;

   -----------------
   -- Is_Terminal --
   -----------------

   function Is_Terminal (Item : Descriptor) return Boolean is
      Mode : aliased C_DWord := 0;
   begin
      if Item = Invalid then
         return False;
      end if;

      --  FILE_TYPE_CHAR is necessary but not sufficient: NUL is a character
      --  device too. GetConsoleMode succeeds only on a real console handle,
      --  which is the question actually being asked.
      if Get_File_Type (To_Handle (Item)) /= File_Type_Char then
         return False;
      end if;

      return Get_Console_Mode (To_Handle (Item), Mode'Access) /= 0;
   end Is_Terminal;

   function Terminal_Name (Item : Descriptor) return String is
   begin
      if Is_Terminal (Item) then
         return "CON";
      else
         return "";
      end if;
   exception
      when others =>
         return "";
   end Terminal_Name;

   ------------
   -- Assign --
   ------------

   function Assign (Item : Descriptor; To : Standard_Stream) return Boolean is
      Which : constant C_DWord :=
        (case To is
            when Stream_Input  => Std_Input_Handle,
            when Stream_Output => Std_Output_Handle,
            when Stream_Error  => Std_Error_Handle);
   begin
      if Item = Invalid then
         return False;
      end if;

      --  Two halves, because this host keeps two things where POSIX keeps one.
      --
      --  The standard *handle* is what CreateProcess reads for a child and
      --  what a later caller of GetStdHandle finds. SetStdHandle moves that.
      --
      --  The C runtime *descriptor* is where this program's own writes go: a
      --  runtime opens its output once and keeps writing there, so moving the
      --  handle alone leaves every Put_Line exactly where it was. A consumer
      --  that wanted `exec > file` for itself found precisely that -- its own
      --  line on the console with the file empty. So the descriptor is moved
      --  too: a runtime descriptor is made for the handle and duplicated over
      --  the standard one, which is what dup2 does on the other hosts in a
      --  single call.
      --
      --  Order matters. The handle first, so that a child started between the
      --  two calls gets the new one rather than the old; then the descriptor,
      --  which only this program reads.
      if Set_Handle_Information
           (To_Handle (Item), Handle_Flag_Inherit, Handle_Flag_Inherit) = 0
      then
         return False;
      end if;

      if Set_Std_Handle (Which, To_Handle (Item)) = 0 then
         return False;
      end if;

      --  And the runtime's own descriptor.
      declare
         --  _open_osfhandle takes ownership of the handle it is given, so what
         --  is handed over is a duplicate: the caller's descriptor stays the
         --  caller's, and closing the temporary below cannot take the file out
         --  from under the stream it was just assigned to.
         Copy : aliased System.Address := System.Null_Address;

         Made : constant Interfaces.C.int :=
           (if Duplicate_Handle
                 (Get_Current_Process, To_Handle (Item), Get_Current_Process,
                  Copy'Access, 0, 1, Duplicate_Same_Access) /= 0
            then Open_Osfhandle (Copy, 0)
            else -1);

         Target : constant Interfaces.C.int :=
           (case To is
               when Stream_Input  => 0,
               when Stream_Output => 1,
               when Stream_Error  => 2);

      begin
         if Made < 0 then
            --  The handle moved and the descriptor did not. Reported rather
            --  than left half done: a caller told this worked would write into
            --  the old place and believe otherwise.
            return False;
         end if;

         --  Three calls in the order they are written, which is the order they
         --  have to happen in: flush what the runtime is holding for the old
         --  destination, put the new descriptor over the standard one, and let
         --  the temporary go. Declarations rather than statements so that the
         --  two answers nobody acts on can say so.
         declare
            Flushed : constant Interfaces.C.int := Flush_Runtime;
            Placed  : constant Interfaces.C.int :=
              Duplicate_Descriptor (Made, Target);
            Closed  : constant Interfaces.C.int := Close_Descriptor (Made);

            pragma Unreferenced (Flushed, Closed);
         begin
            return Placed >= 0;
         end;
      end;
   end Assign;

   ------------------
   -- Native_Value --
   ------------------

   function Native_Value (Item : Descriptor) return Long_Long_Integer is
   begin
      return Long_Long_Integer (Item);
   end Native_Value;

   -----------------------
   -- From_Native_Value --
   -----------------------

   function From_Native_Value (Value : Long_Long_Integer) return Descriptor is
   begin
      if Value < 0 then
         return Invalid;
      end if;

      return Descriptor (Value);
   end From_Native_Value;

end Hostkit.Descriptors;
