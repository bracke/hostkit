--  No clipboard is reached on this host.
package body Hostkit.Rich_Clipboard is

   function Windows_Document (Fragment : String) return String is separate;

   function Put (Fragment, Plain : String) return Boolean is
      pragma Unreferenced (Fragment, Plain);
   begin
      return False;
   end Put;

   procedure Use_Selection (Name : String) is
      pragma Unreferenced (Name);
   begin
      null;
   end Use_Selection;

end Hostkit.Rich_Clipboard;
