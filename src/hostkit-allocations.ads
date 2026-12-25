with System;
with System.Storage_Elements;

--  What the C allocator really gave a block.
--
--  malloc may give more than was asked, and only it knows how much. A program
--  that counts its own allocations needs the number malloc will take back when
--  the block is freed, or the count drifts. Every host can say, each under its
--  own name: malloc_usable_size on Linux, malloc_size on macOS, _msize on
--  Windows.
--
--  Safe to call from inside an allocator: it allocates nothing and needs no
--  elaboration.
package Hostkit.Allocations is

   --  The bytes the block Block holds, which is at least what was asked for.
   --
   --  @param Block A block malloc, calloc or realloc returned and that is not
   --    yet freed; anything else is undefined, as it is for free.
   --  @return The block's usable size; 0 for a null Block, and 0 always on a
   --    host that cannot tell.
   function Usable_Size
     (Block : System.Address) return System.Storage_Elements.Storage_Count;

end Hostkit.Allocations;
