with Hostkit.Host;
with Interfaces.C.Strings;

package body Hostkit.Entry_Abi is
   use Hostkit.Linux_Abi;
   use type Interfaces.C.int;
   use type Interfaces.C.unsigned;

   function C_Statx
     (Descriptor : C_Int;
      Path       : Interfaces.C.Strings.chars_ptr;
      Flags      : C_Int;
      Mask       : C_U32;
      Info       : access Statx_Record) return C_Int
     with Import, Convention => C, External_Name => "statx";

   function O_Directory return Interfaces.C.int is
     (Hostkit.Linux_Abi.O_Directory (Hostkit.Host.Machine_Name));

   function O_Nofollow return Interfaces.C.int is
     (Hostkit.Linux_Abi.O_Nofollow (Hostkit.Host.Machine_Name));

   function Mode_Of (Fd : Interfaces.C.int; Mode : out Interfaces.C.unsigned_short) return Boolean is
      Type_And_Mode : constant C_U32 := Statx_Mode + 1;
      Info          : aliased Statx_Record;
      Empty         : Interfaces.C.Strings.chars_ptr := Interfaces.C.Strings.New_String ("");
      Done          : constant Boolean :=
        C_Statx (Fd, Empty, At_Empty_Path, Type_And_Mode, Info'Access) = 0
        and then (Info.Mask and Type_And_Mode) = Type_And_Mode;
   begin
      Interfaces.C.Strings.Free (Empty);
      Mode := (if Done then Info.Mode else 0);
      return Done;
   end Mode_Of;

end Hostkit.Entry_Abi;
