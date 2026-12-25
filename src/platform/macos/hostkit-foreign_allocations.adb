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
   --  version 16. A field past what a zone's version has is not touched.
   type Zone_Table is record
      Reserved_1, Reserved_2 : System.Address;
      Size                 : Size_Fn;
      Malloc               : Malloc_Fn;
      Calloc               : Calloc_Fn;
      Valloc               : Malloc_Fn;
      Free                 : System.Address;
      Realloc              : Realloc_Fn;
      Destroy              : System.Address;
      Name                 : System.Address;
      Batch_Malloc         : System.Address;
      Batch_Free           : System.Address;
      Introspect           : System.Address;
      Version              : Interfaces.C.unsigned;
      Memalign             : Memalign_Fn;               --  5
      Free_Definite_Size   : System.Address;            --  6
      Pressure_Relief      : System.Address;            --  8
      Claimed_Address      : System.Address;            --  10
      Try_Free_Default     : System.Address;            --  13
      Malloc_With_Options  : Options_Fn;                --  15
      Typed_Malloc         : Typed_Malloc_Fn;           --  16
      Typed_Calloc         : Typed_Calloc_Fn;
      Typed_Realloc        : Typed_Realloc_Fn;
      Typed_Memalign       : Typed_Memalign_Fn;
      Typed_With_Options   : Typed_Options_Fn;
   end record with Convention => C;

   --  A zone wrapped, and its own functions, called once admitted.
   type Original is record
      Zone : System.Address := System.Null_Address;
      Copy : Zone_Table;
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

   function Default_Zone return System.Address
     with Import, Convention => C, External_Name => "malloc_default_zone";

   --  Wrap Zone's allocating functions, as far as its version has them: its
   --  own are kept first, then each is replaced that it has.
   procedure Wrap (Zone : System.Address) is
      Table   : constant Tables.Object_Pointer := Tables.To_Pointer (Zone);
      Version : Interfaces.C.unsigned;
      Locked  : Boolean;
      Kept    : Zone_Table;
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
      Originals (Wrapped + 1) := (Zone => Zone, Copy => Kept);
      Wrapped := Wrapped + 1;

      if Kept.Malloc /= null then
         Table.Malloc := Wrapped_Malloc'Access;
      end if;
      if Kept.Calloc /= null then
         Table.Calloc := Wrapped_Calloc'Access;
      end if;
      if Kept.Valloc /= null then
         Table.Valloc := Wrapped_Valloc'Access;
      end if;
      if Kept.Realloc /= null and then Kept.Size /= null then
         Table.Realloc := Wrapped_Realloc'Access;
      end if;
      if Kept.Memalign /= null then
         Table.Memalign := Wrapped_Memalign'Access;
      end if;
      if Kept.Malloc_With_Options /= null then
         Table.Malloc_With_Options := Wrapped_Options'Access;
      end if;
      if Version >= 16 then
         if Kept.Typed_Malloc /= null then
            Table.Typed_Malloc := Wrapped_Typed_Malloc'Access;
         end if;
         if Kept.Typed_Calloc /= null then
            Table.Typed_Calloc := Wrapped_Typed_Calloc'Access;
         end if;
         if Kept.Typed_Realloc /= null and then Kept.Size /= null then
            Table.Typed_Realloc := Wrapped_Typed_Realloc'Access;
         end if;
         if Kept.Typed_Memalign /= null then
            Table.Typed_Memalign := Wrapped_Typed_Memalign'Access;
         end if;
         if Kept.Typed_With_Options /= null then
            Table.Typed_With_Options := Wrapped_Typed_Options'Access;
         end if;
      end if;

      if Locked and then not Set_Writable (Zone, False) then
         null;  --  Left writable: the zone still works, only less guarded.
      end if;
   end Wrap;

   function Install (Admit : Admit_Function) return Boolean is
      Zones : aliased System.Address := System.Null_Address;
      Count : aliased Interfaces.C.unsigned := 0;
   begin
      Gate := Admit;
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
         --  The zone malloc itself is handed, which forwards to the first.
         Wrap (Default_Zone);
      end if;
      return Wrapped > 0;
   end Install;

end Hostkit.Foreign_Allocations;
