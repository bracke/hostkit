--  The display server's clipboard tools hold one type at a time: refused (see the spec).
package body Hostkit.Rich_Clipboard is

   function Windows_Document (Fragment : String) return String is separate;

   function Put (Fragment, Plain : String) return Boolean is
      pragma Unreferenced (Fragment, Plain);
   begin
      return False;
   end Put;

end Hostkit.Rich_Clipboard;
