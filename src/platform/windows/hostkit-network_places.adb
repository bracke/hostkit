with Ada.Strings.Fixed;
with Ada.Strings.Maps.Constants;
with Ada.Strings.Unbounded;
with Interfaces.C;
with System;

with Hostkit.Fs;
with Hostkit.Windows_Paths;

--  Windows reaches an smb share by its \\server\share path, and only that:
--  WNetAddConnection2W connects to it without a drive letter, and, told it
--  may (CONNECT_INTERACTIVE), shows the Windows credential dialog when the
--  share wants a password the session does not hold. Any other kind of
--  address it cannot open as a folder.
package body Hostkit.Network_Places is

   use Ada.Strings.Unbounded;
   use type Interfaces.C.unsigned_long;

   type Net_Resource is record
      Scope        : Interfaces.C.unsigned_long := 0;
      Kind         : Interfaces.C.unsigned_long := 1;  --  RESOURCETYPE_DISK
      Display_Type : Interfaces.C.unsigned_long := 0;
      Usage        : Interfaces.C.unsigned_long := 0;
      Local_Name   : System.Address := System.Null_Address;
      Remote_Name  : System.Address := System.Null_Address;
      Comment      : System.Address := System.Null_Address;
      Provider     : System.Address := System.Null_Address;
   end record
     with Convention => C;

   function WNet_Add_Connection_2
     (Resource : access Net_Resource;
      Password : System.Address;
      User     : System.Address;
      Flags    : Interfaces.C.unsigned_long) return Interfaces.C.unsigned_long
     with Import => True, Convention => Stdcall, External_Name => "WNetAddConnection2W";

   Connect_Interactive : constant Interfaces.C.unsigned_long := 16#08#;
   No_Error            : constant Interfaces.C.unsigned_long := 0;
   --  Already connected to that server under another name: the folder is
   --  reachable as it is.
   Session_Credential_Conflict : constant Interfaces.C.unsigned_long := 1219;
   Cancelled                   : constant Interfaces.C.unsigned_long := 1223;

   function Connect
     (Address : String;
      Folder  : out UString;
      Detail  : out UString)
      return Connect_Status
   is
      Scheme_End : constant Natural := Ada.Strings.Fixed.Index (Address, "://");
      Scheme     : constant String :=
        (if Scheme_End = 0 then "" else Ada.Strings.Fixed.Translate
           (Address (Address'First .. Scheme_End - 1), Ada.Strings.Maps.Constants.Lower_Case_Map));
   begin
      Folder := Null_Unbounded_String;
      Detail := Null_Unbounded_String;
      if Scheme not in "smb" | "cifs" then
         return Not_Supported;
      end if;
      declare
         Rest  : String := Address (Scheme_End + 3 .. Address'Last);
         Share_End : Natural := 0;
         Slashes   : Natural := 0;
      begin
         --  smb://server/share/a/b: \\server\share\a\b, of which \\server\share
         --  is what is connected.
         for Index in Rest'Range loop
            if Rest (Index) = '/' then
               Rest (Index) := '\';
               Slashes := Slashes + 1;
               if Slashes = 2 and then Share_End = 0 then
                  Share_End := Index - 1;
               end if;
            end if;
         end loop;
         if Slashes = 0 or else Rest'Length = 0 then
            Detail := To_Unbounded_String ("an smb address names a server and a share");
            return Failed;
         end if;
         declare
            Path   : constant String := "\\" & Ada.Strings.Fixed.Trim (Rest, Ada.Strings.Right);
            Share  : aliased Wide_String :=
              Hostkit.Windows_Paths.From_UTF_8
                ("\\" & (if Share_End = 0 then Rest else Rest (Rest'First .. Share_End))) & Wide_Character'Val (0);
            Wanted : aliased Net_Resource := (Remote_Name => Share'Address, others => <>);
            Status : constant Interfaces.C.unsigned_long :=
              WNet_Add_Connection_2 (Wanted'Access, System.Null_Address, System.Null_Address, Connect_Interactive);
            Shown  : constant String :=
              (if Path (Path'Last) = '\' and then Path'Length > 2 then Path (Path'First .. Path'Last - 1) else Path);
         begin
            if Status = Cancelled then
               Detail := To_Unbounded_String ("cancelled");
               return Failed;
            elsif (Status = No_Error or else Status = Session_Credential_Conflict)
              and then Hostkit.Fs."=" (Hostkit.Fs.Kind_Of (Shown), Hostkit.Fs.Directory_Entry)
            then
               Folder := To_Unbounded_String (Shown);
               return Connected;
            end if;
            Detail := To_Unbounded_String ("Windows error" & Interfaces.C.unsigned_long'Image (Status));
            return Failed;
         end;
      end;
   end Connect;

end Hostkit.Network_Places;
