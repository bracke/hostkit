with Interfaces;
with System;

--  macOS: a generic password in the user's default keychain (the login
--  keychain), through the Security framework's keychain calls. Where the
--  keychain is locked, macOS asks the user itself.
package body Hostkit.Secrets is
   use Ada.Strings.Unbounded;
   use type Interfaces.Integer_32, Interfaces.Unsigned_32, System.Address;

   subtype OSStatus is Interfaces.Integer_32;
   subtype UInt32 is Interfaces.Unsigned_32;

   No_Error : constant OSStatus := 0;
   Item_Not_Found : constant OSStatus := -25300;
   Duplicate_Item : constant OSStatus := -25299;
   User_Canceled : constant OSStatus := -128;
   Auth_Failed : constant OSStatus := -25293;
   Interaction_Not_Allowed : constant OSStatus := -25308;
   No_Such_Keychain : constant OSStatus := -25294;
   Not_Available : constant OSStatus := -25291;
   No_Default_Keychain : constant OSStatus := -25307;

   function Add_Generic_Password
     (Keychain : System.Address; Service_Length : UInt32; Service : System.Address; Account_Length : UInt32;
      Account : System.Address; Password_Length : UInt32; Password : System.Address; Item : System.Address)
      return OSStatus
     with Import, Convention => C, External_Name => "SecKeychainAddGenericPassword";
   function Find_Generic_Password
     (Keychains : System.Address; Service_Length : UInt32; Service : System.Address; Account_Length : UInt32;
      Account : System.Address; Password_Length : access UInt32; Password : access System.Address;
      Item : access System.Address) return OSStatus
     with Import, Convention => C, External_Name => "SecKeychainFindGenericPassword";
   function Modify_Item
     (Item : System.Address; Attributes : System.Address; Length : UInt32; Data : System.Address) return OSStatus
     with Import, Convention => C, External_Name => "SecKeychainItemModifyAttributesAndData";
   function Free_Content (Attributes : System.Address; Data : System.Address) return OSStatus
     with Import, Convention => C, External_Name => "SecKeychainItemFreeContent";
   function Delete_Item (Item : System.Address) return OSStatus
     with Import, Convention => C, External_Name => "SecKeychainItemDelete";
   procedure CF_Release (Item : System.Address)
     with Import, Convention => C, External_Name => "CFRelease";

   function Said (Status : OSStatus) return Outcome is
     (case Status is
         when No_Error => Done,
         when Item_Not_Found => Not_Found,
         when User_Canceled | Auth_Failed | Interaction_Not_Allowed => Denied,
         when No_Such_Keychain | Not_Available | No_Default_Keychain => Unavailable,
         when others => Failed);

   --  The item kept under Service and Account, to be released by the
   --  caller, with its secret when Data is asked for.
   function Lookup
     (Service, Account : String; Item : access System.Address; Length : access UInt32;
      Data : access System.Address) return OSStatus
   is
   begin
      return Find_Generic_Password
        (System.Null_Address, UInt32 (Service'Length), Service'Address, UInt32 (Account'Length), Account'Address,
         Length, Data, Item);
   end Lookup;

   function Available return Boolean is (True);

   function Save (Service, Account, Secret : String; Label : String := "") return Outcome is
      pragma Unreferenced (Label);
      Status : OSStatus;
   begin
      if not Valid (Service, Account, Secret) then
         return Failed;
      end if;
      Status := Add_Generic_Password
        (System.Null_Address, UInt32 (Service'Length), Service'Address, UInt32 (Account'Length), Account'Address,
         UInt32 (Secret'Length), Secret'Address, System.Null_Address);
      if Status = Duplicate_Item then
         declare
            Item : aliased System.Address := System.Null_Address;
         begin
            Status := Lookup (Service, Account, Item'Access, null, null);
            if Status = No_Error then
               Status := Modify_Item (Item, System.Null_Address, UInt32 (Secret'Length), Secret'Address);
               CF_Release (Item);
            end if;
         end;
      end if;
      return Said (Status);
   end Save;

   procedure Find
     (Service, Account : String;
      Secret : out Ada.Strings.Unbounded.Unbounded_String;
      Result : out Outcome)
   is
      Length : aliased UInt32 := 0;
      Data : aliased System.Address := System.Null_Address;
      Status : OSStatus;
   begin
      Secret := Null_Unbounded_String;
      if not Valid (Service, Account, "x") then
         Result := Failed;
         return;
      end if;
      Status := Lookup (Service, Account, null, Length'Access, Data'Access);
      Result := Said (Status);
      if Status = No_Error then
         if Length > UInt32 (Max_Secret) then
            Result := Failed;
         elsif Length > 0 and then Data /= System.Null_Address then
            declare
               Value : String (1 .. Natural (Length)) with Import, Address => Data;
            begin
               Secret := To_Unbounded_String (Value);
            end;
         end if;
         Status := Free_Content (System.Null_Address, Data);
      end if;
   end Find;

   function Forget (Service, Account : String) return Outcome is
      Item : aliased System.Address := System.Null_Address;
      Status : OSStatus;
   begin
      if not Valid (Service, Account, "x") then
         return Failed;
      end if;
      Status := Lookup (Service, Account, Item'Access, null, null);
      if Status = No_Error then
         Status := Delete_Item (Item);
         CF_Release (Item);
      end if;
      return Said (Status);
   end Forget;

end Hostkit.Secrets;
