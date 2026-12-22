--  No drag starts here yet: the window keeps its own drag.
package body Hostkit.Drag_Out is

   function Available return Boolean is (False);

   function Start (Glfw_Window : System.Address; Paths : String_Vectors.Vector; Allow_Move : Boolean) return Outcome is
      pragma Unreferenced (Glfw_Window, Paths, Allow_Move);
   begin
      return Not_Started;
   end Start;

end Hostkit.Drag_Out;
