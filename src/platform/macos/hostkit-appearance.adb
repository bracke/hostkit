with Interfaces.C;
with System;

package body Hostkit.Appearance is

   use type System.Address;
   use type Interfaces.C.int;

   type CF_Index is new Interfaces.C.long;
   type CF_String_Encoding is new Interfaces.C.unsigned;
   CF_String_Encoding_UTF8 : constant CF_String_Encoding := 16#0800_0100#;

   function CFStringCreateWithCString
     (Allocator : System.Address; Text : Interfaces.C.char_array; Encoding : CF_String_Encoding)
      return System.Address
     with Import, Convention => C, External_Name => "CFStringCreateWithCString";

   function CFPreferencesCopyAppValue (Key, Application : System.Address) return System.Address
     with Import, Convention => C, External_Name => "CFPreferencesCopyAppValue";

   function CFGetTypeID (Object : System.Address) return Interfaces.C.unsigned_long
     with Import, Convention => C, External_Name => "CFGetTypeID";

   function CFStringGetTypeID return Interfaces.C.unsigned_long
     with Import, Convention => C, External_Name => "CFStringGetTypeID";

   function CFStringGetCString
     (Text : System.Address; Buffer : System.Address; Buffer_Len : CF_Index; Encoding : CF_String_Encoding)
      return Interfaces.C.int
     with Import, Convention => C, External_Name => "CFStringGetCString";

   procedure CFRelease (Object : System.Address)
     with Import, Convention => C, External_Name => "CFRelease";

   Any_Application : constant System.Address
     with Import, Convention => C, External_Name => "kCFPreferencesAnyApplication";

   function CFPreferencesGetAppBooleanValue
     (Key, Application : System.Address; Valid : access Interfaces.C.unsigned_char) return Interfaces.C.unsigned_char
     with Import, Convention => C, External_Name => "CFPreferencesGetAppBooleanValue";

   function Reduced_Motion return Boolean is
      use type Interfaces.C.unsigned_char;
      Key    : constant System.Address :=
        CFStringCreateWithCString (System.Null_Address, Interfaces.C.To_C ("reduceMotion"), CF_String_Encoding_UTF8);
      Domain : constant System.Address :=
        CFStringCreateWithCString (System.Null_Address, Interfaces.C.To_C ("com.apple.universalaccess"),
                                   CF_String_Encoding_UTF8);
      Valid  : aliased Interfaces.C.unsigned_char := 0;
      Result : Boolean := False;
   begin
      if Key /= System.Null_Address and then Domain /= System.Null_Address then
         Result := CFPreferencesGetAppBooleanValue (Key, Domain, Valid'Access) /= 0 and then Valid /= 0;
      end if;
      if Key /= System.Null_Address then
         CFRelease (Key);
      end if;
      if Domain /= System.Null_Address then
         CFRelease (Domain);
      end if;
      return Result;
   end Reduced_Motion;

   function Preferred return Scheme is
      use type Interfaces.C.unsigned_long;
      Key    : constant System.Address :=
        CFStringCreateWithCString (System.Null_Address, Interfaces.C.To_C ("AppleInterfaceStyle"),
                                   CF_String_Encoding_UTF8);
      Value  : System.Address;
      Buffer : aliased Interfaces.C.char_array (1 .. 32) := [others => Interfaces.C.nul];
      Result : Scheme := Light;
   begin
      if Key = System.Null_Address then
         return Unknown;
      end if;
      Value := CFPreferencesCopyAppValue (Key, Any_Application);
      CFRelease (Key);
      --  Light mode leaves the key out; dark mode sets it to "Dark".
      if Value /= System.Null_Address then
         if CFGetTypeID (Value) = CFStringGetTypeID
           and then CFStringGetCString (Value, Buffer'Address, Buffer'Length, CF_String_Encoding_UTF8) /= 0
           and then Interfaces.C.To_Ada (Buffer) = "Dark"
         then
            Result := Dark;
         end if;
         CFRelease (Value);
      end if;
      return Result;
   end Preferred;

end Hostkit.Appearance;
