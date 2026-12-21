with Ada.Strings.Unbounded;

--  A host this crate does not know: it cannot tell how to reach another
--  machine, so it says so.
package body Hostkit.Network_Places is

   function Connect
     (Address : String;
      Folder  : out UString;
      Detail  : out UString)
      return Connect_Status
   is
      pragma Unreferenced (Address);
   begin
      Folder := Ada.Strings.Unbounded.Null_Unbounded_String;
      Detail := Ada.Strings.Unbounded.Null_Unbounded_String;
      return Not_Supported;
   end Connect;

end Hostkit.Network_Places;
