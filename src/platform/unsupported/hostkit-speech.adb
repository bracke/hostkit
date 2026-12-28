--  This host has no speech service this package knows.
package body Hostkit.Speech is

   function Speak (Text : String; Language : String := ""; Rate : Speech_Rate := 100) return Boolean is
      pragma Unreferenced (Text, Language, Rate);
   begin
      return False;
   end Speak;

   function Speaking return Boolean is (False);

   function Failed return Boolean is (False);

   procedure Stop is null;

   procedure Use_Program (Program : String) is null;

end Hostkit.Speech;
