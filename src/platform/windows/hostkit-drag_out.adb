with Ada.Strings.Unbounded;
with Ada.Unchecked_Conversion;
with Hostkit.Windows_Paths;
with Interfaces;
with System.Address_To_Access_Conversions;
with System.Storage_Elements;

--  OLE's drag loop (DoDragDrop), with the shell's own data object for the
--  files (an IShellItemArray's, as Explorer drags them) and a drop source
--  made here: the button up drops, Escape cancels. The loop is modal and
--  takes the mouse itself, so the window waits until the drop is done.
package body Hostkit.Drag_Out is

   use type System.Address;
   use type Interfaces.Unsigned_32;
   use type Interfaces.Integer_32;

   subtype HRESULT is Interfaces.Unsigned_32;
   subtype C_DWord is Interfaces.Unsigned_32;

   S_OK               : constant HRESULT := 0;
   S_False            : constant HRESULT := 1;
   E_No_Interface     : constant HRESULT := 16#8000_4002#;
   E_Pointer          : constant HRESULT := 16#8000_4003#;
   DragDrop_S_Drop    : constant HRESULT := 16#0004_0100#;
   DragDrop_S_Cancel  : constant HRESULT := 16#0004_0101#;
   DragDrop_S_Default : constant HRESULT := 16#0004_0102#;
   Drop_Effect_Copy   : constant C_DWord := 1;
   Drop_Effect_Move   : constant C_DWord := 2;
   MK_LButton         : constant C_DWord := 1;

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

   --  {00000000-0000-0000-C000-000000000046}
   IID_Unknown : constant GUID := (0, 0, 0, [16#C0#, 0, 0, 0, 0, 0, 0, 16#46#]);

   --  {00000121-0000-0000-C000-000000000046}
   IID_Drop_Source : constant GUID := (16#121#, 0, 0, [16#C0#, 0, 0, 0, 0, 0, 0, 16#46#]);

   --  {0000010E-0000-0000-C000-000000000046}
   IID_Data_Object : aliased constant GUID := (16#10E#, 0, 0, [16#C0#, 0, 0, 0, 0, 0, 0, 16#46#]);

   --  {B8C0BD9F-ED24-455C-83E6-D5390C4FE8C4}
   BHID_Data_Object : aliased constant GUID :=
     (16#B8C0_BD9F#, 16#ED24#, 16#455C#, [16#83#, 16#E6#, 16#D5#, 16#39#, 16#0C#, 16#4F#, 16#E8#, 16#C4#]);

   function Ole_Initialize (Reserved : System.Address) return HRESULT
     with Import, Convention => Stdcall, External_Name => "OleInitialize";

   procedure Ole_Uninitialize
     with Import, Convention => Stdcall, External_Name => "OleUninitialize";

   function Do_Drag_Drop
     (Data : System.Address; Source : System.Address; Allowed : C_DWord; Effect : access C_DWord) return HRESULT
     with Import, Convention => Stdcall, External_Name => "DoDragDrop";

   function SH_Parse_Display_Name
     (Name : System.Address; Bind_Context : System.Address; List : access System.Address; Wanted : C_DWord;
      Got  : System.Address) return HRESULT
     with Import, Convention => Stdcall, External_Name => "SHParseDisplayName";

   function SH_Create_Shell_Item_Array_From_ID_Lists
     (Count : Interfaces.Unsigned_32; Lists : System.Address; Items : access System.Address) return HRESULT
     with Import, Convention => Stdcall, External_Name => "SHCreateShellItemArrayFromIDLists";

   procedure Co_Task_Mem_Free (Memory : System.Address)
     with Import, Convention => Stdcall, External_Name => "CoTaskMemFree";

   --  A vtable slot of a COM object: its first word points at the table.
   package Address_Cells is new System.Address_To_Access_Conversions (System.Address);

   function Slot (Object : System.Address; Index : Natural) return System.Address is
      Table : constant System.Address := Address_Cells.To_Pointer (Object).all;
   begin
      return Address_Cells.To_Pointer
        (System.Storage_Elements."+"
           (Table, System.Storage_Elements.Storage_Offset (Index * (System.Address'Size / 8)))).all;
   end Slot;

   type Release_Method is access function (This : System.Address) return Interfaces.Unsigned_32
     with Convention => Stdcall;
   type Bind_Method is access function
     (This   : System.Address; Bind_Context : System.Address; Handler, Iid : access constant GUID;
      Object : access System.Address) return HRESULT
     with Convention => Stdcall;

   function To_Release is new Ada.Unchecked_Conversion (System.Address, Release_Method);
   function To_Bind is new Ada.Unchecked_Conversion (System.Address, Bind_Method);

   --  IUnknown::Release = 2; IShellItemArray::BindToHandler = 3.
   Release_Slot : constant := 2;
   Bind_Slot    : constant := 3;

   procedure Release (Object : in out System.Address) is
      Ignored_Count : Interfaces.Unsigned_32;
   begin
      if Object /= System.Null_Address then
         Ignored_Count := To_Release (Slot (Object, Release_Slot)) (Object);
         Object := System.Null_Address;
      end if;
   end Release;

   --  The drop source: it holds nothing, so it lives as long as Start's
   --  frame and counts no references.

   function Source_Query_Interface
     (This : System.Address; Iid : access constant GUID; Object : access System.Address) return HRESULT
     with Convention => Stdcall;

   function Source_Count (This : System.Address) return Interfaces.Unsigned_32
     with Convention => Stdcall;

   function Source_Query_Continue_Drag
     (This : System.Address; Escape_Pressed : Interfaces.Integer_32; Key_State : C_DWord) return HRESULT
     with Convention => Stdcall;

   function Source_Give_Feedback (This : System.Address; Effect : C_DWord) return HRESULT
     with Convention => Stdcall;

   function Source_Query_Interface
     (This : System.Address; Iid : access constant GUID; Object : access System.Address) return HRESULT is
   begin
      if Object = null then
         return E_Pointer;
      elsif Iid /= null and then (Iid.all = IID_Unknown or else Iid.all = IID_Drop_Source) then
         Object.all := This;
         return S_OK;
      end if;
      Object.all := System.Null_Address;
      return E_No_Interface;
   end Source_Query_Interface;

   function Source_Count (This : System.Address) return Interfaces.Unsigned_32 is
      pragma Unreferenced (This);
   begin
      return 1;
   end Source_Count;

   function Source_Query_Continue_Drag
     (This : System.Address; Escape_Pressed : Interfaces.Integer_32; Key_State : C_DWord) return HRESULT
   is
      pragma Unreferenced (This);
   begin
      if Escape_Pressed /= 0 then
         return DragDrop_S_Cancel;
      elsif (Key_State and MK_LButton) = 0 then
         return DragDrop_S_Drop;
      end if;
      return S_OK;
   end Source_Query_Continue_Drag;

   function Source_Give_Feedback (This : System.Address; Effect : C_DWord) return HRESULT is
      pragma Unreferenced (This, Effect);
   begin
      return DragDrop_S_Default;
   end Source_Give_Feedback;

   type Method_Table is array (0 .. 4) of System.Address
     with Convention => C;

   Source_Table : aliased constant Method_Table :=
     [0 => Source_Query_Interface'Address,
      1 => Source_Count'Address,
      2 => Source_Count'Address,
      3 => Source_Query_Continue_Drag'Address,
      4 => Source_Give_Feedback'Address];

   type Source_Object is record
      Table : System.Address;
   end record
     with Convention => C;

   function Available return Boolean is (True);

   function Start (Glfw_Window : System.Address; Paths : String_Vectors.Vector; Allow_Move : Boolean) return Outcome is
      pragma Unreferenced (Glfw_Window);
      type Address_Array is array (Positive range <>) of aliased System.Address
        with Convention => C;
      Lists   : Address_Array (1 .. Natural (Paths.Length)) := [others => System.Null_Address];
      Count   : Natural := 0;
      Items   : aliased System.Address := System.Null_Address;
      Data    : aliased System.Address := System.Null_Address;
      Source  : aliased constant Source_Object := (Table => Source_Table'Address);
      Effect  : aliased C_DWord := 0;
      Result  : Outcome := Not_Started;
      Started : constant HRESULT := Ole_Initialize (System.Null_Address);
      Dropped : HRESULT;
   begin
      --  OLE's drag needs a single-threaded apartment: a thread already in
      --  another one cannot start it.
      if Started /= S_OK and then Started /= S_False then
         return Not_Started;
      end if;
      for Path of Paths loop
         declare
            Name : aliased constant Wide_String :=
              Hostkit.Windows_Paths.Native (Ada.Strings.Unbounded.To_String (Path));
            List : aliased System.Address := System.Null_Address;
         begin
            if not Failed
                (SH_Parse_Display_Name (Name'Address, System.Null_Address, List'Access, 0, System.Null_Address))
              and then List /= System.Null_Address
            then
               Count := Count + 1;
               Lists (Count) := List;
            end if;
         end;
      end loop;
      if Count > 0
        and then not Failed
          (SH_Create_Shell_Item_Array_From_ID_Lists (Interfaces.Unsigned_32 (Count), Lists'Address, Items'Access))
        and then not Failed
          (To_Bind (Slot (Items, Bind_Slot))
             (Items, System.Null_Address, BHID_Data_Object'Access, IID_Data_Object'Access, Data'Access))
      then
         Dropped :=
           Do_Drag_Drop
             (Data, Source'Address, Drop_Effect_Copy + (if Allow_Move then Drop_Effect_Move else 0), Effect'Access);
         Result :=
           (if Dropped /= DragDrop_S_Drop then Cancelled
            elsif (Effect and Drop_Effect_Move) /= 0 then Moved
            else Copied);
      end if;
      Release (Data);
      Release (Items);
      for Index in 1 .. Count loop
         Co_Task_Mem_Free (Lists (Index));
      end loop;
      Ole_Uninitialize;
      return Result;
   end Start;

end Hostkit.Drag_Out;
