with Interfaces;
with System.Address_To_Access_Conversions;
with System.Storage_Elements;

package body Hostkit.Foreign_Allocations is

   use type Interfaces.C.int;
   use type Interfaces.C.size_t;
   use type Interfaces.C.unsigned;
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
   --  field past what a zone's version has is not touched.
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

   --  Whether Bytes may be given; on no, errno says why.
   function Admitted (Bytes : Size_T) return Boolean is
      Ask : constant Admit_Function := Gate;
   begin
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

   --  The pages Zone's table lies on, made writable (Writable) or read-only:
   --  from version 8 a zone's table is kept read-only.
   function Set_Writable (Zone : System.Address; Writable : Boolean) return Boolean is
      Page  : constant System.Storage_Elements.Integer_Address :=
        System.Storage_Elements.Integer_Address (Page_Size);
      First : constant System.Storage_Elements.Integer_Address :=
        System.Storage_Elements.To_Integer (Zone) / Page * Page;
      Last  : constant System.Storage_Elements.Integer_Address :=
        System.Storage_Elements.To_Integer (Zone) + Zone_Table'Size / 8;
   begin
      return Protect
        (System.Storage_Elements.To_Address (First), Size_T (Last - First),
         (if Writable then PROT_READ + PROT_WRITE else PROT_READ)) = 0;
   end Set_Writable;

   package Tables is new System.Address_To_Access_Conversions (Zone_Table);

   --  Write into Table the functions Item kept (Wrapping False) or the
   --  wrappers it put in their place, for each function wrapped.
   procedure Put (Table : in out Zone_Table; Item : Original; Wrapping : Boolean; Version : Interfaces.C.unsigned) is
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
      if Version >= 15 and then Item.Mine.Malloc_With_Options /= null then
         Table.Malloc_With_Options := Source.Malloc_With_Options;
      end if;
      if Version >= 16 then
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
      end if;
   end Put;

   --  Wrap Zone's allocating functions, as far as its version has them: its
   --  own are kept first, then each is replaced that it has.
   procedure Wrap (Zone : System.Address) is
      Table   : constant Tables.Object_Pointer := Tables.To_Pointer (Zone);
      Version : Interfaces.C.unsigned;
      Locked  : Boolean;
      Kept    : Zone_Table;
      Mine    : Zone_Table;
   begin
      if Zone = System.Null_Address or else Own (Zone) /= null or else Wrapped = Max_Zones then
         return;
      end if;
      Version := Table.Version;
      if Version < 5 then
         return;
      end if;
      Locked := Version >= 8;
      if Locked and then not Set_Writable (Zone, True) then
         return;
      end if;

      Kept.Size := Table.Size;
      Kept.Malloc := Table.Malloc;
      Kept.Calloc := Table.Calloc;
      Kept.Valloc := Table.Valloc;
      Kept.Realloc := Table.Realloc;
      Kept.Memalign := Table.Memalign;
      Kept.Malloc_With_Options := (if Version >= 15 then Table.Malloc_With_Options else null);
      if Version >= 16 then
         Kept.Typed_Malloc := Table.Typed_Malloc;
         Kept.Typed_Calloc := Table.Typed_Calloc;
         Kept.Typed_Realloc := Table.Typed_Realloc;
         Kept.Typed_Memalign := Table.Typed_Memalign;
         Kept.Typed_With_Options := Table.Typed_With_Options;
      end if;
      Mine := (others => <>);
      Mine.Malloc := (if Kept.Malloc /= null then Wrapped_Malloc'Access else null);
      Mine.Calloc := (if Kept.Calloc /= null then Wrapped_Calloc'Access else null);
      Mine.Valloc := (if Kept.Valloc /= null then Wrapped_Valloc'Access else null);
      Mine.Realloc := (if Kept.Realloc /= null and then Kept.Size /= null then Wrapped_Realloc'Access else null);
      Mine.Memalign := (if Kept.Memalign /= null then Wrapped_Memalign'Access else null);
      Mine.Malloc_With_Options := (if Kept.Malloc_With_Options /= null then Wrapped_Options'Access else null);
      if Version >= 16 then
         Mine.Typed_Malloc := (if Kept.Typed_Malloc /= null then Wrapped_Typed_Malloc'Access else null);
         Mine.Typed_Calloc := (if Kept.Typed_Calloc /= null then Wrapped_Typed_Calloc'Access else null);
         Mine.Typed_Realloc :=
           (if Kept.Typed_Realloc /= null and then Kept.Size /= null then Wrapped_Typed_Realloc'Access else null);
         Mine.Typed_Memalign := (if Kept.Typed_Memalign /= null then Wrapped_Typed_Memalign'Access else null);
         Mine.Typed_With_Options :=
           (if Kept.Typed_With_Options /= null then Wrapped_Typed_Options'Access else null);
      end if;
      Originals (Wrapped + 1) := (Zone => Zone, Copy => Kept, Mine => Mine);
      Wrapped := Wrapped + 1;
      Put (Table.all, Originals (Wrapped), Wrapping => True, Version => Version);

      if Locked and then not Set_Writable (Zone, False) then
         null;  --  Left writable: the zone still works, only less guarded.
      end if;
   end Wrap;

   --  Put back each zone's own functions (Wrapping False) or the wrappers.
   procedure Put_All (Wrapping : Boolean) is
   begin
      for Index in 1 .. Wrapped loop
         declare
            Zone    : constant System.Address := Originals (Index).Zone;
            Table   : constant Tables.Object_Pointer := Tables.To_Pointer (Zone);
            Version : constant Interfaces.C.unsigned := Table.Version;
            Locked  : constant Boolean := Version >= 8;
         begin
            if not Locked or else Set_Writable (Zone, True) then
               Put (Table.all, Originals (Index), Wrapping, Version);
               if Locked and then not Set_Writable (Zone, False) then
                  null;
               end if;
            end if;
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

   function Install (Admit : Admit_Function) return Boolean is
      Zones : aliased System.Address := System.Null_Address;
      Count : aliased Interfaces.C.unsigned := 0;
   begin
      Gate := Admit;
      if not Handlers_Set then
         Handlers_Set := At_Fork (Before_Fork'Access, After_Fork_Parent'Access, After_Fork_Child'Access) = 0;
         if not Handlers_Set then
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
         end if;
      end if;
      return Wrapped > 0;
   end Install;

end Hostkit.Foreign_Allocations;
