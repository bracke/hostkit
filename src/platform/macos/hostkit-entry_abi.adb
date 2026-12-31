with Hostkit.Darwin_Symbols;

package body Hostkit.Entry_Abi is
   use Hostkit.Darwin_Abi;
   use type Interfaces.C.int;

   function C_Fstat (Descriptor : C_Int; Info : access Stat_Record) return C_Int
     with Import, Convention => C, External_Name => Hostkit.Darwin_Symbols.Fstat;

   function Mode_Of (Fd : Interfaces.C.int; Mode : out Interfaces.C.unsigned_short) return Boolean is
      Info : aliased Stat_Record;
      Done : constant Boolean := C_Fstat (Fd, Info'Access) = 0;
   begin
      Mode := (if Done then Info.Mode else 0);
      return Done;
   end Mode_Of;

end Hostkit.Entry_Abi;
