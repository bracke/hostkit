with Interfaces.C;
with System;
with Hostkit.Windows_Paths;

--  Windows: the Credential Manager, a generic credential per service and
--  account, kept for this user on this machine (CRED_PERSIST_LOCAL_MACHINE).
--  Its target is "service/account"; its user name the account, checked when
--  read, so that two pairs whose joined names agree are still told apart.
package body Hostkit.Secrets is
   use Ada.Strings.Unbounded;
   use type Interfaces.C.int, Interfaces.Unsigned_32, System.Address;

   subtype DWORD is Interfaces.Unsigned_32;

   type Credential is record
      Flags, Kind : DWORD := 0;
      Target_Name, Comment : System.Address := System.Null_Address;
      Written_Low, Written_High : DWORD := 0;
      Blob_Size : DWORD := 0;
      Blob : System.Address := System.Null_Address;
      Persist, Attribute_Count : DWORD := 0;
      Attributes, Target_Alias, User_Name : System.Address := System.Null_Address;
   end record with Convention => C;

   Generic_Kind : constant DWORD := 1;
   Local_Machine : constant DWORD := 2;
   Not_Found_Error : constant DWORD := 1168;
   No_Logon_Session : constant DWORD := 1312;
   Access_Denied : constant DWORD := 5;

   function Cred_Write (Item : access Credential; Flags : DWORD) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "CredWriteW";
   function Cred_Read (Target : System.Address; Kind, Flags : DWORD; Item : out System.Address)
     return Interfaces.C.int with Import, Convention => Stdcall, External_Name => "CredReadW";
   function Cred_Delete (Target : System.Address; Kind, Flags : DWORD) return Interfaces.C.int
     with Import, Convention => Stdcall, External_Name => "CredDeleteW";
   procedure Cred_Free (Buffer : System.Address)
     with Import, Convention => Stdcall, External_Name => "CredFree";
   function Get_Last_Error return DWORD
     with Import, Convention => Stdcall, External_Name => "GetLastError";

   function Wide (Value : String) return Wide_String is
     (Hostkit.Windows_Paths.From_UTF_8 (Value) & Wide_Character'Val (0));

   function Target (Service, Account : String) return Wide_String is (Wide (Service & "/" & Account));

   function Failure return Outcome is
     (case Get_Last_Error is
         when Not_Found_Error => Not_Found,
         when No_Logon_Session => Unavailable,
         when Access_Denied => Denied,
         when others => Failed);

   --  The NUL-terminated UTF-16 text at Where, as UTF-8.
   function Text_At (Where : System.Address) return String is
      Units : Wide_String (1 .. Max_Name + 1) with Import, Address => Where;
      Last : Natural := 0;
   begin
      if Where = System.Null_Address then
         return "";
      end if;
      --  Read no further than a name may reach: the credential holds it
      --  NUL-terminated, and one longer is none of ours.
      for I in Units'Range loop
         exit when Units (I) = Wide_Character'Val (0);
         Last := I;
      end loop;
      return (if Last = Units'Last then "" else Hostkit.Windows_Paths.To_UTF_8 (Units (1 .. Last)));
   end Text_At;

   function Available return Boolean is (True);

   function Save (Service, Account, Secret : String; Label : String := "") return Outcome is
      pragma Unreferenced (Label);
      Name : aliased constant Wide_String := Target (Service, Account);
      User : aliased constant Wide_String := Wide (Account);
      Value : aliased constant String := Secret;
      Item : aliased Credential;
   begin
      if not Valid (Service, Account, Secret) then
         return Failed;
      end if;
      Item.Kind := Generic_Kind;
      Item.Target_Name := Name'Address;
      Item.User_Name := User'Address;
      Item.Blob_Size := DWORD (Value'Length);
      Item.Blob := Value'Address;
      Item.Persist := Local_Machine;
      return (if Cred_Write (Item'Access, 0) /= 0 then Done else Failure);
   end Save;

   procedure Find
     (Service, Account : String;
      Secret : out Ada.Strings.Unbounded.Unbounded_String;
      Result : out Outcome)
   is
      Name : aliased constant Wide_String := Target (Service, Account);
      Found : System.Address := System.Null_Address;
   begin
      Secret := Null_Unbounded_String;
      if not Valid (Service, Account, "x") then
         Result := Failed;
         return;
      end if;
      if Cred_Read (Name'Address, Generic_Kind, 0, Found) = 0 then
         Result := Failure;
         return;
      end if;
      declare
         Item : Credential with Import, Address => Found;
      begin
         if Text_At (Item.User_Name) /= Account then
            Result := Not_Found;
         elsif Item.Blob_Size > DWORD (Max_Secret) then
            Result := Failed;
         else
            if Item.Blob_Size > 0 then
               declare
                  Value : String (1 .. Natural (Item.Blob_Size)) with Import, Address => Item.Blob;
               begin
                  Secret := To_Unbounded_String (Value);
               end;
            end if;
            Result := Done;
         end if;
      end;
      Cred_Free (Found);
   end Find;

   function Forget (Service, Account : String) return Outcome is
      Name : aliased constant Wide_String := Target (Service, Account);
      Secret : Unbounded_String;
      Result : Outcome;
   begin
      if not Valid (Service, Account, "x") then
         return Failed;
      end if;
      --  Only ours: the one whose user name is this account.
      Find (Service, Account, Secret, Result);
      if Result /= Done then
         return Result;
      end if;
      return (if Cred_Delete (Name'Address, Generic_Kind, 0) /= 0 then Done else Failure);
   end Forget;

end Hostkit.Secrets;
