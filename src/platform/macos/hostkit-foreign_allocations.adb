with Interfaces;
with System.Address_To_Access_Conversions;
with System.Storage_Elements;

package body Hostkit.Foreign_Allocations is

   use type Interfaces.C.int;
   use type Interfaces.C.size_t;
   use type Interfaces.C.unsigned;
   use type Interfaces.Unsigned_32;
   use type Interfaces.Unsigned_64;
   use type System.Address;
   use type System.Storage_Elements.Integer_Address;

   subtype Size_T is Interfaces.C.size_t;
   subtype Type_Id is Interfaces.Unsigned_64;
   subtype Options is Interfaces.Unsigned_64;
   type Size_Fn is access function (Zone, Ptr : System.Address) return Size_T with Convention => C;
   type Malloc_Fn is access function (Zone : System.Address; Size : Size_T) return System.Address
     with Convention => C;
   type Calloc_Fn is access function (Zone : System.Address; Count, Size : Size_T) return System.Address
     with Convention => C;
   type Realloc_Fn is access function (Zone, Ptr : System.Address; Size : Size_T) return System.Address
     with Convention => C;
   type Memalign_Fn is access function (Zone : System.Address; Alignment, Size : Size_T) return System.Address
     with Convention => C;
   type Options_Fn is access function
     (Zone : System.Address; Alignment, Size : Size_T; Flags : Options) return System.Address
     with Convention => C;
   type Typed_Malloc_Fn is access function
     (Zone : System.Address; Size : Size_T; Id : Type_Id) return System.Address
     with Convention => C;
   type Typed_Calloc_Fn is access function
     (Zone : System.Address; Count, Size : Size_T; Id : Type_Id) return System.Address
     with Convention => C;
   type Typed_Realloc_Fn is access function
     (Zone, Ptr : System.Address; Size : Size_T; Id : Type_Id) return System.Address
     with Convention => C;
   type Typed_Memalign_Fn is access function
     (Zone : System.Address; Alignment, Size : Size_T; Id : Type_Id) return System.Address
     with Convention => C;
   type Typed_Options_Fn is access function
     (Zone : System.Address; Alignment, Size : Size_T; Flags : Options; Id : Type_Id) return System.Address
     with Convention => C;

   --  malloc_zone_t (<malloc/malloc.h>), through the typed operations of
   --  version 16; a field's comment names the version that added it. A
   --  field past what a zone's version has is neither read nor written.
   type Zone_Table is record
      Reserved_1, Reserved_2 : System.Address := System.Null_Address;
      Size                 : Size_Fn := null;
      Malloc               : Malloc_Fn := null;
      Calloc               : Calloc_Fn := null;
      Valloc               : Malloc_Fn := null;
      Free                 : System.Address := System.Null_Address;
      Realloc              : Realloc_Fn := null;
      Destroy              : System.Address := System.Null_Address;
      Name                 : System.Address := System.Null_Address;
      Batch_Malloc         : System.Address := System.Null_Address;
      Batch_Free           : System.Address := System.Null_Address;
      Introspect           : System.Address := System.Null_Address;
      Version              : Interfaces.C.unsigned := 0;
      Memalign             : Memalign_Fn := null;  --  5
      Free_Definite_Size   : System.Address := System.Null_Address;  --  6
      Pressure_Relief      : System.Address := System.Null_Address;  --  8
      Claimed_Address      : System.Address := System.Null_Address;  --  10
      Try_Free_Default     : System.Address := System.Null_Address;  --  13
      Malloc_With_Options  : Options_Fn := null;  --  15
      Typed_Malloc         : Typed_Malloc_Fn := null;  --  16
      Typed_Calloc         : Typed_Calloc_Fn := null;
      Typed_Realloc        : Typed_Realloc_Fn := null;
      Typed_Memalign       : Typed_Memalign_Fn := null;
      Typed_With_Options   : Typed_Options_Fn := null;
   end record with Convention => C;

   --  A zone wrapped: its own functions, called once admitted, and the
   --  wrappers put in their place (null where a function was left alone).
   type Original is record
      Zone : System.Address := System.Null_Address;
      Copy : Zone_Table;
      Mine : Zone_Table;
   end record;

   Max_Zones : constant := 32;
   type Original_Array is array (1 .. Max_Zones) of Original;

   Originals : Original_Array;
   Wrapped   : Natural := 0 with Atomic;
   Gate      : Admit_Function := null with Atomic;

   ENOMEM : constant := 12;

   function Error_Location return access Interfaces.C.int
     with Import, Convention => C, External_Name => "__error";

   --  The functions Zone had before it was wrapped.
   function Own (Zone : System.Address) return access constant Zone_Table is
   begin
      for Index in 1 .. Wrapped loop
         if Originals (Index).Zone = Zone then
            return Originals (Index).Copy'Unrestricted_Access;
         end if;
      end loop;
      return null;
   end Own;

   --  Set while Install checks that the wrappers are reached, and set by
   --  them when they are: an allocator that does not go through the zone
   --  tables (Apple silicon CI: malloc never came to them) is no hook.
   Probing, Reached : Boolean := False with Atomic;

   --  The thread's mark for Begin_Unasked, in a pthread key: read and set
   --  without allocating, unlike thread-local storage, whose first use on a
   --  thread asks malloc for it.
   subtype Key_Type is Interfaces.C.unsigned_long;
   Key      : aliased Key_Type := 0;
   Key_Made : Boolean := False with Atomic;

   function Key_Create (Made : access Key_Type; Destructor : System.Address) return Interfaces.C.int
     with Import, Convention => C, External_Name => "pthread_key_create";
   function Get_Specific (K : Key_Type) return System.Address
     with Import, Convention => C, External_Name => "pthread_getspecific";
   function Set_Specific (K : Key_Type; Value : System.Address) return Interfaces.C.int
     with Import, Convention => C, External_Name => "pthread_setspecific";

   --  Any address that is not null marks the thread.
   Marked : aliased constant Interfaces.C.int := 1;

   procedure Begin_Unasked is
   begin
      if Key_Made and then Set_Specific (Key, Marked'Address) /= 0 then
         null;  --  Unmarked: its allocations are asked as C's are.
      end if;
   end Begin_Unasked;

   procedure End_Unasked is
   begin
      if Key_Made and then Set_Specific (Key, System.Null_Address) /= 0 then
         null;
      end if;
   end End_Unasked;

   --  Whether Bytes may be given; on no, errno says why.
   function Admitted (Bytes : Size_T) return Boolean is
      Ask : constant Admit_Function := Gate;
   begin
      if Probing then
         Reached := True;
         return True;
      end if;
      if Key_Made and then Get_Specific (Key) /= System.Null_Address then
         return True;
      end if;
      if Ask = null or else Ask (Bytes) then
         return True;
      end if;
      Error_Location.all := ENOMEM;
      return False;
   end Admitted;

   --  Count times Size, or Size_T'Last when that overflows.
   function Product (Count, Size : Size_T) return Size_T is
     (if Size /= 0 and then Count > Size_T'Last / Size then Size_T'Last else Count * Size);

   function Wrapped_Malloc (Zone : System.Address; Size : Size_T) return System.Address
     with Convention => C;
   function Wrapped_Malloc (Zone : System.Address; Size : Size_T) return System.Address is
     (if Admitted (Size) then Own (Zone).Malloc (Zone, Size) else System.Null_Address);

   function Wrapped_Calloc (Zone : System.Address; Count, Size : Size_T) return System.Address
     with Convention => C;
   function Wrapped_Calloc (Zone : System.Address; Count, Size : Size_T) return System.Address is
     (if Admitted (Product (Count, Size)) then Own (Zone).Calloc (Zone, Count, Size) else System.Null_Address);

   function Wrapped_Valloc (Zone : System.Address; Size : Size_T) return System.Address
     with Convention => C;
   function Wrapped_Valloc (Zone : System.Address; Size : Size_T) return System.Address is
     (if Admitted (Size) then Own (Zone).Valloc (Zone, Size) else System.Null_Address);

   --  What growing Ptr to Size adds.
   function Growth (Zone, Ptr : System.Address; Size : Size_T) return Size_T is
     (declare
         Before : constant Size_T :=
           (if Ptr = System.Null_Address then 0 else Own (Zone).Size (Zone, Ptr));
      begin
         (if Size > Before then Size - Before else 0));

   function Wrapped_Realloc (Zone, Ptr : System.Address; Size : Size_T) return System.Address
     with Convention => C;
   function Wrapped_Realloc (Zone, Ptr : System.Address; Size : Size_T) return System.Address is
     (if Growth (Zone, Ptr, Size) = 0 or else Admitted (Growth (Zone, Ptr, Size))
      then Own (Zone).Realloc (Zone, Ptr, Size) else System.Null_Address);

   function Wrapped_Memalign (Zone : System.Address; Alignment, Size : Size_T) return System.Address
     with Convention => C;
   function Wrapped_Memalign (Zone : System.Address; Alignment, Size : Size_T) return System.Address is
     (if Admitted (Size) then Own (Zone).Memalign (Zone, Alignment, Size) else System.Null_Address);

   function Wrapped_Options
     (Zone : System.Address; Alignment, Size : Size_T; Flags : Options) return System.Address
     with Convention => C;
   function Wrapped_Options
     (Zone : System.Address; Alignment, Size : Size_T; Flags : Options) return System.Address is
     (if Admitted (Size) then Own (Zone).Malloc_With_Options (Zone, Alignment, Size, Flags)
      else System.Null_Address);

   function Wrapped_Typed_Malloc (Zone : System.Address; Size : Size_T; Id : Type_Id) return System.Address
     with Convention => C;
   function Wrapped_Typed_Malloc (Zone : System.Address; Size : Size_T; Id : Type_Id) return System.Address is
     (if Admitted (Size) then Own (Zone).Typed_Malloc (Zone, Size, Id) else System.Null_Address);

   function Wrapped_Typed_Calloc
     (Zone : System.Address; Count, Size : Size_T; Id : Type_Id) return System.Address
     with Convention => C;
   function Wrapped_Typed_Calloc
     (Zone : System.Address; Count, Size : Size_T; Id : Type_Id) return System.Address is
     (if Admitted (Product (Count, Size)) then Own (Zone).Typed_Calloc (Zone, Count, Size, Id)
      else System.Null_Address);

   function Wrapped_Typed_Realloc
     (Zone, Ptr : System.Address; Size : Size_T; Id : Type_Id) return System.Address
     with Convention => C;
   function Wrapped_Typed_Realloc
     (Zone, Ptr : System.Address; Size : Size_T; Id : Type_Id) return System.Address is
     (if Growth (Zone, Ptr, Size) = 0 or else Admitted (Growth (Zone, Ptr, Size))
      then Own (Zone).Typed_Realloc (Zone, Ptr, Size, Id) else System.Null_Address);

   function Wrapped_Typed_Memalign
     (Zone : System.Address; Alignment, Size : Size_T; Id : Type_Id) return System.Address
     with Convention => C;
   function Wrapped_Typed_Memalign
     (Zone : System.Address; Alignment, Size : Size_T; Id : Type_Id) return System.Address is
     (if Admitted (Size) then Own (Zone).Typed_Memalign (Zone, Alignment, Size, Id) else System.Null_Address);

   function Wrapped_Typed_Options
     (Zone : System.Address; Alignment, Size : Size_T; Flags : Options; Id : Type_Id) return System.Address
     with Convention => C;
   function Wrapped_Typed_Options
     (Zone : System.Address; Alignment, Size : Size_T; Flags : Options; Id : Type_Id) return System.Address is
     (if Admitted (Size) then Own (Zone).Typed_With_Options (Zone, Alignment, Size, Flags, Id)
      else System.Null_Address);

   type Address_List is array (Natural range <>) of System.Address with Convention => C;

   function Task_Self return Interfaces.Unsigned_32;
   Task_Port : Interfaces.Unsigned_32
     with Import, Volatile, Convention => C, External_Name => "mach_task_self_";
   function Task_Self return Interfaces.Unsigned_32 is (Task_Port);

   function All_Zones
     (Target : Interfaces.Unsigned_32; Reader : System.Address; Zones : access System.Address;
      Count : access Interfaces.C.unsigned) return Interfaces.C.int
     with Import, Convention => C, External_Name => "malloc_get_all_zones";

   function Protect (Start : System.Address; Length : Size_T; Prot : Interfaces.C.int) return Interfaces.C.int
     with Import, Convention => C, External_Name => "mprotect";
   function Page_Size return Interfaces.C.int
     with Import, Convention => C, External_Name => "getpagesize";

   PROT_READ  : constant := 1;
   PROT_WRITE : constant := 2;

   function Region
     (Target : Interfaces.Unsigned_32; Address, Size : access Interfaces.Unsigned_64;
      Flavor : Interfaces.C.int; Info : System.Address; Count, Object : access Interfaces.Unsigned_32)
      return Interfaces.C.int
     with Import, Convention => C, External_Name => "mach_vm_region";

   VM_REGION_BASIC_INFO_64 : constant := 9;
   type Region_Info is array (0 .. 9) of Interfaces.Unsigned_32 with Convention => C;

   --  The protection of the page Zone's table starts on, as the host has it.
   function Protection_At (Zone : System.Address; Protection : out Interfaces.Unsigned_32) return Boolean is
      At_Zone : constant Interfaces.Unsigned_64 :=
        Interfaces.Unsigned_64 (System.Storage_Elements.To_Integer (Zone));
      Start   : aliased Interfaces.Unsigned_64 := At_Zone;
      Size    : aliased Interfaces.Unsigned_64 := 0;
      Info    : aliased Region_Info := [others => 0];
      Count   : aliased Interfaces.Unsigned_32 := Region_Info'Length - 1;
      Object  : aliased Interfaces.Unsigned_32 := 0;
   begin
      Protection := 0;
      if Region (Task_Self, Start'Access, Size'Access, VM_REGION_BASIC_INFO_64, Info'Address, Count'Access,
                 Object'Access) /= 0
        or else Start > At_Zone
      then
         return False;
      end if;
      Protection := Info (0);
      return True;
   end Protection_At;

   --  Give the pages Zone's table lies on Protection.
   function Protect_Table (Zone : System.Address; Protection : Interfaces.Unsigned_32) return Boolean is
      Page  : constant System.Storage_Elements.Integer_Address :=
        System.Storage_Elements.Integer_Address (Page_Size);
      First : constant System.Storage_Elements.Integer_Address :=
        System.Storage_Elements.To_Integer (Zone) / Page * Page;
      Last  : constant System.Storage_Elements.Integer_Address :=
        System.Storage_Elements.To_Integer (Zone) + Zone_Table'Size / 8;
   begin
      return Protect
        (System.Storage_Elements.To_Address (First), Size_T (Last - First), Interfaces.C.int (Protection)) = 0;
   end Protect_Table;

   package Tables is new System.Address_To_Access_Conversions (Zone_Table);

   function Tables_Pointer (Zone : System.Address) return Tables.Object_Pointer renames Tables.To_Pointer;

   --  Run Change on Zone's table, made writable first if it is not, and put
   --  back as it was after; False, changing nothing, when that cannot be done.
   generic
      with procedure Change;
   function With_Table_Writable (Zone : System.Address) return Boolean;

   function With_Table_Writable (Zone : System.Address) return Boolean is
      Was   : Interfaces.Unsigned_32;
      Needs : Boolean;
   begin
      if not Protection_At (Zone, Was) then
         --  As malloc.h has it: tables from version 8 on are kept read-only.
         Was := (if Tables_Pointer (Zone).Version >= 8 then PROT_READ else PROT_READ or PROT_WRITE);
      end if;
      Needs := (Was and PROT_WRITE) = 0;
      if Needs and then not Protect_Table (Zone, Was or PROT_WRITE) then
         return False;
      end if;
      Change;
      if Needs and then not Protect_Table (Zone, Was) then
         null;  --  Left writable: the zone still works, only less guarded.
      end if;
      return True;
   end With_Table_Writable;

   --  Write into Table the functions Item kept (Wrapping False) or the
   --  wrappers it put in their place, for each function wrapped.
   procedure Put (Table : in out Zone_Table; Item : Original; Wrapping : Boolean) is
      Source : constant Zone_Table := (if Wrapping then Item.Mine else Item.Copy);
   begin
      if Item.Mine.Malloc /= null then
         Table.Malloc := Source.Malloc;
      end if;
      if Item.Mine.Calloc /= null then
         Table.Calloc := Source.Calloc;
      end if;
      if Item.Mine.Valloc /= null then
         Table.Valloc := Source.Valloc;
      end if;
      if Item.Mine.Realloc /= null then
         Table.Realloc := Source.Realloc;
      end if;
      if Item.Mine.Memalign /= null then
         Table.Memalign := Source.Memalign;
      end if;
      if Item.Mine.Malloc_With_Options /= null then
         Table.Malloc_With_Options := Source.Malloc_With_Options;
      end if;
      if Item.Mine.Typed_Malloc /= null then
         Table.Typed_Malloc := Source.Typed_Malloc;
      end if;
      if Item.Mine.Typed_Calloc /= null then
         Table.Typed_Calloc := Source.Typed_Calloc;
      end if;
      if Item.Mine.Typed_Realloc /= null then
         Table.Typed_Realloc := Source.Typed_Realloc;
      end if;
      if Item.Mine.Typed_Memalign /= null then
         Table.Typed_Memalign := Source.Typed_Memalign;
      end if;
      if Item.Mine.Typed_With_Options /= null then
         Table.Typed_With_Options := Source.Typed_With_Options;
      end if;
   end Put;

   --  Wrap Zone's allocating functions, as far as its version has them: its
   --  own are kept first, then each is replaced that it has.
   procedure Wrap (Zone : System.Address) is
      Table : constant Tables.Object_Pointer := Tables.To_Pointer (Zone);
      Kept  : Zone_Table;
      Mine  : Zone_Table;

      procedure Change is
      begin
         Originals (Wrapped + 1) := (Zone => Zone, Copy => Kept, Mine => Mine);
         Wrapped := Wrapped + 1;
         Put (Table.all, Originals (Wrapped), Wrapping => True);
      end Change;

      function Changed is new With_Table_Writable (Change);
   begin
      if Zone = System.Null_Address or else Own (Zone) /= null or else Wrapped = Max_Zones
        or else Table.Version < 5
      then
         return;
      end if;

      Kept.Size := Table.Size;
      Kept.Malloc := Table.Malloc;
      Kept.Calloc := Table.Calloc;
      Kept.Valloc := Table.Valloc;
      Kept.Realloc := Table.Realloc;
      Kept.Memalign := Table.Memalign;
      Mine.Malloc := (if Kept.Malloc /= null then Wrapped_Malloc'Access else null);
      Mine.Calloc := (if Kept.Calloc /= null then Wrapped_Calloc'Access else null);
      Mine.Valloc := (if Kept.Valloc /= null then Wrapped_Valloc'Access else null);
      Mine.Realloc := (if Kept.Realloc /= null and then Kept.Size /= null then Wrapped_Realloc'Access else null);
      Mine.Memalign := (if Kept.Memalign /= null then Wrapped_Memalign'Access else null);
      if Table.Version >= 15 then
         Kept.Malloc_With_Options := Table.Malloc_With_Options;
         Mine.Malloc_With_Options := (if Kept.Malloc_With_Options /= null then Wrapped_Options'Access else null);
      end if;
      if Table.Version >= 16 then
         Kept.Typed_Malloc := Table.Typed_Malloc;
         Kept.Typed_Calloc := Table.Typed_Calloc;
         Kept.Typed_Realloc := Table.Typed_Realloc;
         Kept.Typed_Memalign := Table.Typed_Memalign;
         Kept.Typed_With_Options := Table.Typed_With_Options;
         Mine.Typed_Malloc := (if Kept.Typed_Malloc /= null then Wrapped_Typed_Malloc'Access else null);
         Mine.Typed_Calloc := (if Kept.Typed_Calloc /= null then Wrapped_Typed_Calloc'Access else null);
         Mine.Typed_Realloc :=
           (if Kept.Typed_Realloc /= null and then Kept.Size /= null then Wrapped_Typed_Realloc'Access else null);
         Mine.Typed_Memalign := (if Kept.Typed_Memalign /= null then Wrapped_Typed_Memalign'Access else null);
         Mine.Typed_With_Options :=
           (if Kept.Typed_With_Options /= null then Wrapped_Typed_Options'Access else null);
      end if;
      declare
         --  When it cannot be written, it is left as it was and its
         --  allocations are not asked.
         Done : constant Boolean := Changed (Zone) with Unreferenced;
      begin
         null;
      end;
   end Wrap;

   --  Put back each zone's own functions (Wrapping False) or the wrappers.
   procedure Put_All (Wrapping : Boolean) is
   begin
      for Index in 1 .. Wrapped loop
         declare
            Zone : constant System.Address := Originals (Index).Zone;

            procedure Change is
            begin
               Put (Tables.To_Pointer (Zone).all, Originals (Index), Wrapping);
            end Change;

            function Changed is new With_Table_Writable (Change);
            --  When it cannot be written now, it is left as it is.
            Done : constant Boolean := Changed (Zone) with Unreferenced;
         begin
            null;
         end;
      end loop;
   end Put_All;

   --  A forked child must reach exec with nothing of this program's in its
   --  allocator, and CI on Apple silicon showed one that never did with the
   --  zones wrapped: each fork unwraps them first, and only the parent wraps
   --  them again. The child keeps none, and Wrapped is 0 there.
   procedure Before_Fork with Convention => C;
   procedure Before_Fork is
   begin
      Put_All (Wrapping => False);
   end Before_Fork;

   procedure After_Fork_Parent with Convention => C;
   procedure After_Fork_Parent is
   begin
      Put_All (Wrapping => True);
   end After_Fork_Parent;

   procedure After_Fork_Child with Convention => C;
   procedure After_Fork_Child is
   begin
      Wrapped := 0;
   end After_Fork_Child;

   type Fork_Handler is access procedure with Convention => C;
   function At_Fork (Prepare, Parent, Child : Fork_Handler) return Interfaces.C.int
     with Import, Convention => C, External_Name => "pthread_atfork";

   Handlers_Set : Boolean := False;

   function C_Malloc (Size : Size_T) return System.Address
     with Import, Convention => C, External_Name => "malloc";
   procedure C_Free (Block : System.Address)
     with Import, Convention => C, External_Name => "free";

   --  Whether malloc of Size comes to the wrappers.
   function Comes_Through (Size : Size_T) return Boolean is
      Block : System.Address;
   begin
      Reached := False;
      Probing := True;
      Block := C_Malloc (Size);
      Probing := False;
      C_Free (Block);
      return Reached;
   end Comes_Through;

   --  A large block: what the guard is for. Small ones on Intel CI took a
   --  fast path past the zone tables, and are seen at the footprint's next
   --  read instead.
   Large : constant Size_T := 4 * 1_024 * 1_024;

   function Default_Zone return System.Address
     with Import, Convention => C, External_Name => "malloc_default_zone";

   type Reason is (None, No_Fork_Handlers, No_Zones, None_Writable, Large_Missed);
   Last_Refusal : Reason := None;

   function Refusal return String is
     (case Last_Refusal is
         when None             => "",
         when No_Fork_Handlers => "pthread_atfork refused the fork handlers",
         when No_Zones         => "malloc_get_all_zones listed no zone",
         when None_Writable    => "no zone's table could be written",
         when Large_Missed     => "malloc of a large block did not come to the wrapped zones");

   function Install (Admit : Admit_Function) return Boolean is
      Zones : aliased System.Address := System.Null_Address;
      Count : aliased Interfaces.C.unsigned := 0;
   begin
      Gate := Admit;
      Last_Refusal := None;
      --  Made before any zone is wrapped, so a wrapper never waits on it.
      if not Key_Made then
         Key_Made := Key_Create (Key'Access, System.Null_Address) = 0;
      end if;
      if not Handlers_Set then
         Handlers_Set := At_Fork (Before_Fork'Access, After_Fork_Parent'Access, After_Fork_Child'Access) = 0;
         if not Handlers_Set then
            Last_Refusal := No_Fork_Handlers;
            return False;
         end if;
      end if;
      if Wrapped = 0 then
         if All_Zones (Task_Self, System.Null_Address, Zones'Access, Count'Access) = 0
           and then Zones /= System.Null_Address and then Count > 0
         then
            declare
               List : constant Address_List (1 .. Natural (Count))
                 with Import, Address => Zones;
            begin
               for Zone of List loop
                  Wrap (Zone);
               end loop;
            end;
         else
            Last_Refusal := No_Zones;
            return False;
         end if;
         if Wrapped = 0 then
            Last_Refusal := None_Writable;
            return False;
         end if;
         --  On Intel CI malloc came to them only through the default zone,
         --  which forwards to the registered ones without their tables, so
         --  that one is wrapped too when they alone are not reached.
         if not Comes_Through (Large) then
            Wrap (Default_Zone);
            if not Comes_Through (Large) then
               Last_Refusal := Large_Missed;
               Put_All (Wrapping => False);
               Wrapped := 0;
               return False;
            end if;
         end if;
      end if;
      Last_Refusal := None;
      return Wrapped > 0;
   end Install;

end Hostkit.Foreign_Allocations;
