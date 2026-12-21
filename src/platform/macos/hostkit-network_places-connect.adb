with Ada.Strings.Maps.Constants;
separate (Hostkit.Network_Places)
--  macOS mounts smb, afp, nfs, ftp and WebDAV (http, https) addresses under
--  /Volumes with AppleScript's mount volume, the Finder's Connect to Server,
--  which asks for a password in the system's own dialog and keeps it in the
--  keychain when told to. It has no sftp of its own.
function Connect
  (Address : String;
   Folder  : out UString;
   Detail  : out UString)
   return Connect_Status
is
   Output, Errors : Unbounded_String;
   Status         : Integer;
   Scheme_End     : constant Natural := Ada.Strings.Fixed.Index (Address, "://");
   Scheme         : constant String :=
     (if Scheme_End = 0 then "" else Ada.Strings.Fixed.Translate
        (Address (Address'First .. Scheme_End - 1), Ada.Strings.Maps.Constants.Lower_Case_Map));
   Quoted         : Unbounded_String;
begin
   Folder := Null_Unbounded_String;
   Detail := Null_Unbounded_String;
   if Scheme not in "smb" | "cifs" | "afp" | "nfs" | "ftp" | "http" | "https" then
      return Not_Supported;
   end if;
   --  An AppleScript string: a quote and a backslash escaped.
   for Item of Address loop
      if Item in '"' | '\' then
         Append (Quoted, '\');
      end if;
      Append (Quoted, Item);
   end loop;
   if not Run ("/usr/bin/osascript",
               [+"-e", To_Unbounded_String ("POSIX path of (mount volume """ & To_String (Quoted) & """)")],
               Output, Errors, Status)
   then
      Detail := To_Unbounded_String ("mount volume did not finish");
      return Failed;
   end if;
   declare
      Path : constant String := Trimmed (To_String (Output));
   begin
      if Status = 0 and then Is_Folder (Path) then
         Folder := To_Unbounded_String (Path);
         return Connected;
      end if;
   end;
   Detail := To_Unbounded_String (Trimmed (To_String (Errors)));
   return Failed;
end Connect;
