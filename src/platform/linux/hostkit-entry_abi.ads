with Hostkit.Linux_Abi;
with Interfaces.C;

--  The open(2) flags and the one question the shared bodies that work inside
--  a held directory need, where Linux and macOS differ. macOS has its own
--  package of this name; only one of the two is ever in a build.
private package Hostkit.Entry_Abi is

   O_Nonblock          : constant Interfaces.C.int := Hostkit.Linux_Abi.O_Nonblock;
   O_Cloexec           : constant Interfaces.C.int := Hostkit.Linux_Abi.O_Cloexec;
   O_Wronly            : constant Interfaces.C.int := Hostkit.Linux_Abi.O_Wronly;
   O_Creat             : constant Interfaces.C.int := Hostkit.Linux_Abi.O_Creat;
   O_Excl              : constant Interfaces.C.int := Hostkit.Linux_Abi.O_Excl;
   At_Symlink_Nofollow : constant Interfaces.C.int := 16#100#;

   --  O_DIRECTORY and O_NOFOLLOW, which differ between Linux machines.
   function O_Directory return Interfaces.C.int;
   function O_Nofollow return Interfaces.C.int;

   --  The st_mode of an open descriptor.
   --
   --  @param Fd Descriptor to ask.
   --  @param Mode Its type and permission bits; 0 when this returns False.
   --  @return True when the host answered.
   function Mode_Of (Fd : Interfaces.C.int; Mode : out Interfaces.C.unsigned_short) return Boolean;

end Hostkit.Entry_Abi;
