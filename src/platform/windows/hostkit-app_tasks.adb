with Ada.Unchecked_Conversion;
with Interfaces.C;
with System.Address_To_Access_Conversions;
with System.Storage_Elements;

with Hostkit.Host;
with Hostkit.Windows_Command_Line;
with Hostkit.Windows_Paths;

--  The taskbar button's jump list: its "Tasks" are shell links to this
--  program with each task's arguments, made through COM as the shell's
--  documentation sets out (ICustomDestinationList: BeginList, AddUserTasks
--  with an IObjectArray of IShellLinkW, AppendCategory for the recent
--  list, CommitList). A link's title is its
--  PKEY_Title, set through its IPropertyStore. No application ID is set:
--  the shell gives the program's own (from its path) to both the list and
--  its windows, so the list is the one their button shows.
--
--  Each COM method is called through its object's vtable at its slot, with
--  exactly its own arguments, as Hostkit.Trash does.
package body Hostkit.App_Tasks is

   use type System.Address;
   use type Interfaces.C.unsigned_long;

   subtype C_DWord is Interfaces.C.unsigned_long;

   type HRESULT is new Interfaces.Unsigned_32;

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

   --  {77F10CF0-3DB5-4966-B520-B7C54FD35ED6}
   CLSID_Destination_List : aliased constant GUID :=
     (16#77F1_0CF0#, 16#3DB5#, 16#4966#, [16#B5#, 16#20#, 16#B7#, 16#C5#, 16#4F#, 16#D3#, 16#5E#, 16#D6#]);

   --  {6332DEBF-87B5-4670-90C0-5E57B408A49E}
   IID_Custom_Destination_List : aliased constant GUID :=
     (16#6332_DEBF#, 16#87B5#, 16#4670#, [16#90#, 16#C0#, 16#5E#, 16#57#, 16#B4#, 16#08#, 16#A4#, 16#9E#]);

   --  {2D3468C1-36A7-43B6-AC24-D3F02FD9607A}
   CLSID_Enumerable_Object_Collection : aliased constant GUID :=
     (16#2D34_68C1#, 16#36A7#, 16#43B6#, [16#AC#, 16#24#, 16#D3#, 16#F0#, 16#2F#, 16#D9#, 16#60#, 16#7A#]);

   --  {5632B1A4-E38A-400A-928A-D4CD63230295}
   IID_Object_Collection : aliased constant GUID :=
     (16#5632_B1A4#, 16#E38A#, 16#400A#, [16#92#, 16#8A#, 16#D4#, 16#CD#, 16#63#, 16#23#, 16#02#, 16#95#]);

   --  {92CA9DCD-5622-4BBA-A805-5E9F541BD8C9}
   IID_Object_Array : aliased constant GUID :=
     (16#92CA_9DCD#, 16#5622#, 16#4BBA#, [16#A8#, 16#05#, 16#5E#, 16#9F#, 16#54#, 16#1B#, 16#D8#, 16#C9#]);

   --  {00021401-0000-0000-C000-000000000046}
   CLSID_Shell_Link : aliased constant GUID :=
     (16#0002_1401#, 0, 0, [16#C0#, 0, 0, 0, 0, 0, 0, 16#46#]);

   --  {000214F9-0000-0000-C000-000000000046}
   IID_Shell_Link_W : aliased constant GUID :=
     (16#0002_14F9#, 0, 0, [16#C0#, 0, 0, 0, 0, 0, 0, 16#46#]);

   --  {886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99}
   IID_Property_Store : aliased constant GUID :=
     (16#886D_8EEB#, 16#8CF2#, 16#4446#, [16#8D#, 16#02#, 16#CD#, 16#BA#, 16#1D#, 16#BD#, 16#CF#, 16#99#]);

   type Property_Key is record
      Format : GUID;
      Id     : C_DWord;
   end record
     with Convention => C;

   --  PKEY_Title: {F29F85E0-4FF9-1068-AB91-08002B27B3D9}, 2.
   PKEY_Title : aliased constant Property_Key :=
     ((16#F29F_85E0#, 16#4FF9#, 16#1068#, [16#AB#, 16#91#, 16#08#, 16#00#, 16#2B#, 16#27#, 16#B3#, 16#D9#]), 2);

   --  A PROPVARIANT holding a VT_LPWSTR: its type, three reserved words,
   --  the string, and the rest of the union (24 bytes on 64-bit Windows).
   type Prop_Variant is record
      Kind       : Interfaces.Unsigned_16 := 0;
      Reserved_1 : Interfaces.Unsigned_16 := 0;
      Reserved_2 : Interfaces.Unsigned_16 := 0;
      Reserved_3 : Interfaces.Unsigned_16 := 0;
      Value      : System.Address := System.Null_Address;
      Rest       : System.Address := System.Null_Address;
   end record
     with Convention => C;

   VT_LPWSTR : constant Interfaces.Unsigned_16 := 31;

   function Co_Initialize_Ex (Reserved : System.Address; Model : C_DWord) return HRESULT
     with Import, Convention => Stdcall, External_Name => "CoInitializeEx";

   procedure Co_Uninitialize
     with Import, Convention => Stdcall, External_Name => "CoUninitialize";

   function Co_Create_Instance
     (Class   : access constant GUID;
      Outer   : System.Address;
      Context : C_DWord;
      Iid     : access constant GUID;
      Object  : access System.Address)
      return HRESULT
     with Import, Convention => Stdcall, External_Name => "CoCreateInstance";

   Coinit_Apartment_Threaded : constant C_DWord := 16#2#;
   Coinit_Disable_Ole1dde    : constant C_DWord := 16#4#;
   Clsctx_Inproc_Server      : constant C_DWord := 16#1#;

   --  A vtable slot of a COM object: its first word points at the table.
   package Address_Cells is new System.Address_To_Access_Conversions (System.Address);

   function Slot (Object : System.Address; Index : Natural) return System.Address is
      Table : constant System.Address := Address_Cells.To_Pointer (Object).all;
   begin
      return Address_Cells.To_Pointer
        (System.Storage_Elements."+"
           (Table, System.Storage_Elements.Storage_Offset (Index * (System.Address'Size / 8)))).all;
   end Slot;

   --  The methods called, by signature. IUnknown is 0 .. 2 on every interface.
   type Query_Method is access function
     (This : System.Address; Iid : access constant GUID; Object : access System.Address) return HRESULT
     with Convention => Stdcall;
   type Release_Method is access function (This : System.Address) return Interfaces.Unsigned_32
     with Convention => Stdcall;
   type Begin_List_Method is access function
     (This : System.Address; Min_Slots : access Interfaces.C.unsigned; Iid : access constant GUID;
      Removed : access System.Address) return HRESULT
     with Convention => Stdcall;
   type Object_Method is access function (This, Object : System.Address) return HRESULT
     with Convention => Stdcall;
   type Category_Method is access function (This, Title, Items : System.Address) return HRESULT
     with Convention => Stdcall;
   type Plain_Method is access function (This : System.Address) return HRESULT
     with Convention => Stdcall;
   type Text_Method is access function (This, Text : System.Address) return HRESULT
     with Convention => Stdcall;
   type Icon_Method is access function (This, Path : System.Address; Index : Interfaces.C.int) return HRESULT
     with Convention => Stdcall;
   type Set_Value_Method is access function
     (This : System.Address; Key : access constant Property_Key; Value : System.Address) return HRESULT
     with Convention => Stdcall;

   function To_Query is new Ada.Unchecked_Conversion (System.Address, Query_Method);
   function To_Release is new Ada.Unchecked_Conversion (System.Address, Release_Method);
   function To_Begin_List is new Ada.Unchecked_Conversion (System.Address, Begin_List_Method);
   function To_Object is new Ada.Unchecked_Conversion (System.Address, Object_Method);
   function To_Category is new Ada.Unchecked_Conversion (System.Address, Category_Method);
   function To_Plain is new Ada.Unchecked_Conversion (System.Address, Plain_Method);
   function To_Text is new Ada.Unchecked_Conversion (System.Address, Text_Method);
   function To_Icon is new Ada.Unchecked_Conversion (System.Address, Icon_Method);
   function To_Set_Value is new Ada.Unchecked_Conversion (System.Address, Set_Value_Method);

   --  IUnknown: QueryInterface = 0, Release = 2.
   --  ICustomDestinationList: BeginList = 4, AppendCategory = 5,
   --  AddUserTasks = 7, CommitList = 8.
   --  IObjectCollection: AddObject = 5.
   --  IShellLinkW: SetDescription = 7, SetArguments = 11,
   --  SetIconLocation = 17, SetPath = 20.
   --  IPropertyStore: SetValue = 6, Commit = 7.
   Query_Slot            : constant := 0;
   Release_Slot          : constant := 2;
   Begin_List_Slot       : constant := 4;
   Append_Category_Slot  : constant := 5;
   Add_User_Tasks_Slot   : constant := 7;
   Commit_List_Slot      : constant := 8;
   Add_Object_Slot       : constant := 5;
   Set_Description_Slot  : constant := 7;
   Set_Arguments_Slot    : constant := 11;
   Set_Icon_Slot         : constant := 17;
   Set_Path_Slot         : constant := 20;
   Set_Value_Slot        : constant := 6;
   Commit_Slot           : constant := 7;

   procedure Release (Object : in out System.Address) is
      Ignored_Count : Interfaces.Unsigned_32;
   begin
      if Object /= System.Null_Address then
         Ignored_Count := To_Release (Slot (Object, Release_Slot)) (Object);
         Object := System.Null_Address;
      end if;
   end Release;

   function Wide_Of (Text : String) return Wide_String is
     (Hostkit.Windows_Paths.From_UTF_8 (Text) & Wide_Character'Val (0));

   --  The arguments as one command line, each quoted as the C runtime
   --  parses it back.
   function Command_Line (Arguments : String_Vectors.Vector) return String is
      Result : Ada.Strings.Unbounded.Unbounded_String;
   begin
      for Argument of Arguments loop
         if Ada.Strings.Unbounded.Length (Result) > 0 then
            Ada.Strings.Unbounded.Append (Result, " ");
         end if;
         Ada.Strings.Unbounded.Append
           (Result, Hostkit.Windows_Command_Line.Quote_Argument (Ada.Strings.Unbounded.To_String (Argument)));
      end loop;
      return Ada.Strings.Unbounded.To_String (Result);
   end Command_Line;

   --  A shell link starting this program with Item's arguments, titled.
   function Link_For (Program : Wide_String; Item : App_Task) return System.Address is
      Link    : aliased System.Address := System.Null_Address;
      Store   : aliased System.Address := System.Null_Address;
      Title   : aliased constant Wide_String := Wide_Of (Ada.Strings.Unbounded.To_String (Item.Title));
      Command : aliased constant Wide_String := Wide_Of (Command_Line (Item.Arguments));
      Tooltip : aliased constant Wide_String :=
        Wide_Of (Ada.Strings.Unbounded.To_String
                   (if Ada.Strings.Unbounded.Length (Item.Description) > 0 then Item.Description else Item.Title));
      Value   : aliased Prop_Variant;
      Ignored : HRESULT;
   begin
      if Failed
          (Co_Create_Instance (CLSID_Shell_Link'Access, System.Null_Address, Clsctx_Inproc_Server,
                               IID_Shell_Link_W'Access, Link'Access))
      then
         return System.Null_Address;
      end if;
      if Failed (To_Text (Slot (Link, Set_Path_Slot)) (Link, Program'Address))
        or else Failed (To_Text (Slot (Link, Set_Arguments_Slot)) (Link, Command'Address))
      then
         Release (Link);
         return System.Null_Address;
      end if;
      Ignored := To_Icon (Slot (Link, Set_Icon_Slot)) (Link, Program'Address, 0);
      Ignored := To_Text (Slot (Link, Set_Description_Slot)) (Link, Tooltip'Address);
      --  The title the list shows: without it a task has none.
      if Failed (To_Query (Slot (Link, Query_Slot)) (Link, IID_Property_Store'Access, Store'Access)) then
         Release (Link);
         return System.Null_Address;
      end if;
      Value.Kind := VT_LPWSTR;
      Value.Value := Title'Address;
      if Failed (To_Set_Value (Slot (Store, Set_Value_Slot)) (Store, PKEY_Title'Access, Value'Address))
        or else Failed (To_Plain (Slot (Store, Commit_Slot)) (Store))
      then
         Release (Store);
         Release (Link);
         return System.Null_Address;
      end if;
      Release (Store);
      return Link;
   end Link_For;

   --  A new collection of links for Items; Null_Address when none can be made.
   function Collection_Of (Program : Wide_String; Items : Task_Vectors.Vector) return System.Address is
      Collection : aliased System.Address := System.Null_Address;
      Ignored    : HRESULT;
   begin
      if Failed
          (Co_Create_Instance (CLSID_Enumerable_Object_Collection'Access, System.Null_Address,
                               Clsctx_Inproc_Server, IID_Object_Collection'Access, Collection'Access))
      then
         return System.Null_Address;
      end if;
      for Item of Items loop
         declare
            Link : System.Address := Link_For (Program, Item);
         begin
            if Link /= System.Null_Address then
               Ignored := To_Object (Slot (Collection, Add_Object_Slot)) (Collection, Link);
               Release (Link);
            end if;
         end;
      end loop;
      return Collection;
   end Collection_Of;

   --  The IObjectArray of a collection (a reference of its own); Null_Address when it has none.
   function Array_Of (Collection : System.Address) return System.Address is
      Items : aliased System.Address := System.Null_Address;
   begin
      if Collection = System.Null_Address
        or else Failed (To_Query (Slot (Collection, Query_Slot)) (Collection, IID_Object_Array'Access, Items'Access))
      then
         return System.Null_Address;
      end if;
      return Items;
   end Array_Of;

   procedure Set
     (Tasks        : Task_Vectors.Vector;
      Recent_Title : String := "";
      Recent       : Task_Vectors.Vector := Task_Vectors.Empty_Vector;
      Desktop_Id   : String := "")
   is
      Outcome : Publication;
   begin
      Publish (Outcome, Tasks, Recent_Title, Recent, "", Task_Vectors.Empty_Vector, Desktop_Id);
   end Set;

   procedure Publish
     (Result       : out Publication;
      Tasks        : Task_Vectors.Vector;
      Recent_Title : String;
      Recent       : Task_Vectors.Vector;
      Other_Title  : String;
      Other        : Task_Vectors.Vector;
      Desktop_Id   : String)
   is
      pragma Unreferenced (Desktop_Id);
      Program    : aliased constant Wide_String := Wide_Of (Hostkit.Host.Executable_Path);
      Accepted   : Boolean := True;
      Initialize : constant HRESULT :=
        Co_Initialize_Ex (System.Null_Address, Coinit_Apartment_Threaded or Coinit_Disable_Ole1dde);
      List       : aliased System.Address := System.Null_Address;
      Removed    : aliased System.Address := System.Null_Address;
      Task_Set   : System.Address := System.Null_Address;
      Task_Items : System.Address := System.Null_Address;
      Place_Set  : System.Address := System.Null_Address;
      Places     : System.Address := System.Null_Address;
      Slots      : aliased Interfaces.C.unsigned := 0;
      procedure Category (Title : String; Items : Task_Vectors.Vector) is
         Heading : aliased constant Wide_String := Wide_Of (Title);
      begin
         if Items.Is_Empty then
            return;
         end if;
         Place_Set := Collection_Of (Program, Items);
         Places := Array_Of (Place_Set);
         if Title = "" or else Places = System.Null_Address or else
           Failed (To_Category (Slot (List, Append_Category_Slot)) (List, Heading'Address, Places))
         then
            Accepted := False;
         end if;
         Release (Places);
         Release (Place_Set);
      end Category;

      procedure Finish is
      begin
         Release (Places);
         Release (Place_Set);
         Release (Task_Items);
         Release (Task_Set);
         Release (Removed);
         Release (List);
         --  Only a call that began COM here ends it (another mode already set
         --  on this thread is the caller's).
         if not Failed (Initialize) then
            Co_Uninitialize;
         end if;
      end Finish;
   begin
      Result := Refused;
      if Program'Length <= 1
        or else Failed
          (Co_Create_Instance (CLSID_Destination_List'Access, System.Null_Address, Clsctx_Inproc_Server,
                               IID_Custom_Destination_List'Access, List'Access))
        or else Failed
          (To_Begin_List (Slot (List, Begin_List_Slot)) (List, Slots'Access, IID_Object_Array'Access, Removed'Access))
      then
         Finish;
         return;
      end if;
      --  The recent list first: the shell shows categories above the tasks.
      --  A list committed with neither takes any offered before away.
      Category (Recent_Title, Recent);
      Category (Other_Title, Other);
      if not Tasks.Is_Empty then
         Task_Set := Collection_Of (Program, Tasks);
         Task_Items := Array_Of (Task_Set);
         if Task_Items = System.Null_Address or else
           Failed (To_Object (Slot (List, Add_User_Tasks_Slot)) (List, Task_Items))
         then
            Accepted := False;
         end if;
      end if;
      if not Failed (To_Plain (Slot (List, Commit_List_Slot)) (List)) and then Accepted then
         Result := Published;
      end if;
      Finish;
   exception
      when others =>
         --  A shell without jump lists: the button keeps what it has.
         Finish;
   end Publish;

   procedure Take_Chosen (Found : out Boolean; Chosen : out App_Task) is
   begin
      Found := False;
      Chosen := (others => <>);
   end Take_Chosen;

end Hostkit.App_Tasks;
