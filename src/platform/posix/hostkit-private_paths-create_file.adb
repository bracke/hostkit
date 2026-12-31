with GNAT.OS_Lib;
with Hostkit.Fs;
with Hostkit.Regular_Files;

--  Owner-only from the open itself (O_EXCL, mode 0600), then the access ACL
--  a folder's default may have added taken off.
separate (Hostkit.Private_Paths)
function Create_File
  (Path : String;
   Item : out Hostkit.Descriptors.Descriptor) return Create_Outcome
is
   use type GNAT.OS_Lib.File_Descriptor;
   E_Exist : constant := 17;
   Fd      : GNAT.OS_Lib.File_Descriptor;
begin
   Item := Hostkit.Descriptors.From_Native_Value (-1);
   GNAT.OS_Lib.Set_Errno (0);
   Fd := Hostkit.Regular_Files.Create_New (Path, 8#600#);
   if Fd = GNAT.OS_Lib.Invalid_FD then
      return (if GNAT.OS_Lib.Errno = E_Exist then Already_Exists else Create_Error);
   elsif not Restrict_Open_File (Integer (Fd)) then
      GNAT.OS_Lib.Close (Fd);
      declare
         Ignored : constant Boolean := Hostkit.Fs.Delete_File (Path);
      begin
         return Create_Error;
      end;
   end if;
   Item := Hostkit.Descriptors.From_Native_Value (Long_Long_Integer (Fd));
   return Created;
end Create_File;
