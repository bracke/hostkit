package body Hostkit.Desktop_Background is

   --  No known way to ask this host.
   function Is_Supported return Boolean is (False);

   function Set (Picture : String) return Boolean is
      pragma Unreferenced (Picture);
   begin
      return False;
   end Set;

end Hostkit.Desktop_Background;
