--  A host with no keyring Hostkit knows: nothing is kept.
package body Hostkit.Secrets is

   function Available return Boolean is (False);

   function Save (Service, Account, Secret : String; Label : String := "") return Outcome is
     (if Valid (Service, Account, Secret) and then Label'Length <= Max_Name then Unavailable else Failed);

   procedure Find
     (Service, Account : String;
      Secret : out Ada.Strings.Unbounded.Unbounded_String;
      Result : out Outcome)
   is
   begin
      Secret := Ada.Strings.Unbounded.Null_Unbounded_String;
      Result := (if Valid (Service, Account, "x") then Unavailable else Failed);
   end Find;

   function Forget (Service, Account : String) return Outcome is
     (if Valid (Service, Account, "x") then Unavailable else Failed);

end Hostkit.Secrets;
