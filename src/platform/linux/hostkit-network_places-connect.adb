separate (Hostkit.Network_Places)
--  Linux has no one way: KDE's kio-fuse makes any address KIO reaches a
--  folder under the user's runtime directory, and asks for a password with
--  KDE's own dialog; GNOME's GVfs mounts it (gio mount) and, with its FUSE
--  part running, gives a folder for it (gio info's "local path"). gio mount
--  started without a terminal cannot ask, so a share that wants a password
--  GVfs does not already hold fails there.
function Connect
  (Address : String;
   Folder  : out UString;
   Detail  : out UString)
   return Connect_Status
is
   Output, Errors : Unbounded_String;
   Status         : Integer;
   Gdbus          : constant String := Hostkit.Process.Locate ("gdbus");
   Gio            : constant String := Hostkit.Process.Locate ("gio");
   Tried          : Boolean := False;

   function After (Text, Mark : String) return String is
      At_Mark : constant Natural := Ada.Strings.Fixed.Index (Text, Mark);
   begin
      return (if At_Mark = 0 then Text else Text (At_Mark + Mark'Length .. Text'Last));
   end After;
begin
   Folder := Null_Unbounded_String;
   Detail := Null_Unbounded_String;
   if Gdbus /= "" then
      Tried := True;
      if Run (Gdbus,
              [+"call", +"--session", +"--dest", +"org.kde.KIOFuse", +"--object-path", +"/org/kde/KIOFuse",
               +"--method", +"org.kde.KIOFuse.VFS.mountUrl", +Address],
              Output, Errors, Status)
        and then Status = 0
      then
         --  ('/run/user/1000/kio-fuse-AbCd/smb/server/share',)
         declare
            Text  : constant String := To_String (Output);
            First : constant Natural := Ada.Strings.Fixed.Index (Text, "'");
            Last  : constant Natural := Ada.Strings.Fixed.Index (Text, "'", Ada.Strings.Backward);
         begin
            if First > 0 and then Last > First and then Is_Folder (Text (First + 1 .. Last - 1)) then
               Folder := To_Unbounded_String (Text (First + 1 .. Last - 1));
               return Connected;
            end if;
         end;
      elsif Ada.Strings.Fixed.Index (To_String (Errors), "CannotMount") > 0 then
         --  kio-fuse is there and could not reach it: GVfs would not either.
         Detail := To_Unbounded_String (Trimmed (After (To_String (Errors), ": ")));
         return Failed;
      end if;
   end if;
   if Gio /= "" then
      Tried := True;
      if not Run (Gio, [+"mount", +Address], Output, Errors, Status) then
         Detail := To_Unbounded_String ("gio mount did not finish");
         return Failed;
      end if;
      declare
         Mount_Errors : constant String := Trimmed (To_String (Errors));
      begin
         if Run (Gio, [+"info", +Address], Output, Errors, Status) and then Status = 0 then
            declare
               Text : constant String := To_String (Output);
               Mark : constant String := "local path: ";
               At_Mark : constant Natural := Ada.Strings.Fixed.Index (Text, Mark);
               Stop : Natural;
            begin
               if At_Mark > 0 then
                  Stop := Ada.Strings.Fixed.Index (Text (At_Mark .. Text'Last), [Ada.Characters.Latin_1.LF]);
                  if Stop = 0 then
                     Stop := Text'Last + 1;
                  end if;
                  if Is_Folder (Text (At_Mark + Mark'Length .. Stop - 1)) then
                     Folder := To_Unbounded_String (Text (At_Mark + Mark'Length .. Stop - 1));
                     return Connected;
                  end if;
               end if;
            end;
         end if;
         Detail := To_Unbounded_String (if Mount_Errors /= "" then Mount_Errors else Trimmed (To_String (Errors)));
         return Failed;
      end;
   end if;
   return (if Tried then Failed else Not_Supported);
end Connect;
