with Interfaces.C.Strings;
with System;
package body Hostkit.Media.Mpris is
   pragma Linker_Options ("-l:libsystemd.so.0");
   package C renames Interfaces.C;
   package CS renames C.Strings;
   subtype Ptr is System.Address;
   Nil : constant Ptr := System.Null_Address;
   use type C.int, Ptr, CS.chars_ptr;
   subtype Num is C.int;
   subtype Str is C.char_array;
   type Handler is access function (Msg, Data, Error : Ptr) return Num with Convention => C;
   function Receive (Msg, Data, Error : Ptr) return Num with Convention => C;
   function Open_User (Bus : out Ptr) return Num
     with Import, Convention => C, External_Name => "sd_bus_open_user";
   function Request_Name (Bus : Ptr; Name : Str; Flags : Interfaces.Unsigned_64) return Num
     with Import, Convention => C, External_Name => "sd_bus_request_name";
   function Add_Object (Bus, Slot : Ptr; Path : Str; Fn : Handler; Data : Ptr) return Num
     with Import, Convention => C, External_Name => "sd_bus_add_object";
   function Process (Bus, Reply : Ptr) return Num
     with Import, Convention => C, External_Name => "sd_bus_process";
   function Flush_Close_Unref (Bus : Ptr) return Ptr
     with Import, Convention => C, External_Name => "sd_bus_flush_close_unref";
   function Message_Unref (Msg : Ptr) return Ptr
     with Import, Convention => C, External_Name => "sd_bus_message_unref";
   function Message_New_Method_Return (Call : Ptr; Reply : out Ptr) return Num
     with Import, Convention => C, External_Name => "sd_bus_message_new_method_return";
   function Message_New_Signal (Bus : Ptr; Msg : out Ptr; Path, Iface, Name : Str) return Num
     with Import, Convention => C, External_Name => "sd_bus_message_new_signal";
   function Message_Get_Interface (Msg : Ptr) return CS.chars_ptr
     with Import, Convention => C, External_Name => "sd_bus_message_get_interface";
   function Message_Get_Member (Msg : Ptr) return CS.chars_ptr
     with Import, Convention => C, External_Name => "sd_bus_message_get_member";
   function Message_Append_Basic (Msg : Ptr; Kind : C.char; Data : Ptr) return Num
     with Import, Convention => C, External_Name => "sd_bus_message_append_basic";
   function Message_Read_Basic (Msg : Ptr; Kind : C.char; Data : Ptr) return Num
     with Import, Convention => C, External_Name => "sd_bus_message_read_basic";
   function Message_Open_Container (Msg : Ptr; Kind : C.char; Types : Str) return Num
     with Import, Convention => C, External_Name => "sd_bus_message_open_container";
   function Message_Close_Container (Msg : Ptr) return Num
     with Import, Convention => C, External_Name => "sd_bus_message_close_container";
   function Message_Enter_Container (Msg : Ptr; Kind : C.char; Types : Str) return Num
     with Import, Convention => C, External_Name => "sd_bus_message_enter_container";
   function Send (Bus, Msg, Cookie : Ptr) return Num
     with Import, Convention => C, External_Name => "sd_bus_send";
   use type C.size_t;
   function New_Call (Bus : Ptr; Msg : out Ptr; Dest, Path, Iface, Member : Str) return Num
     with Import, Convention => C, External_Name => "sd_bus_message_new_method_call";
   function No_Reply (Msg : Ptr; Value : Num) return Num
     with Import, Convention => C, External_Name => "sd_bus_message_set_expect_reply";
   function Skip (Msg : Ptr; Types : Str) return Num
     with Import, Convention => C, External_Name => "sd_bus_message_skip";
   function Get_Path (Msg : Ptr) return CS.chars_ptr
     with Import, Convention => C, External_Name => "sd_bus_message_get_path";
   Tray : constant String := "org.kde.StatusNotifierItem";
   Tray_Path : constant String := "/StatusNotifierItem";
   Menu_Path : constant String := "/MediaMenu";
   Menu_API : constant String := "com.canonical.dbusmenu";
   Watcher : constant String := "org.kde.StatusNotifierWatcher";
   Watcher_Path : constant String := "/StatusNotifierWatcher";
   Root : constant String := "org.mpris.MediaPlayer2";
   Player : constant String := Root & ".Player";
   Properties : constant String := "org.freedesktop.DBus.Properties";
   Object : constant String := "/org/mpris/MediaPlayer2";
   Bus : Ptr := Nil;
   Current : Snapshot;
   Pending : Event;
   Error_Status : exception;
   function S (V : Text) return String renames Ada.Strings.Unbounded.To_String;
   function Z (V : String) return Str is (C.To_C (V));
   function Track return String is
      N : constant String := Current.Generation'Image;
   begin
      return Object & "/Track/" & N (2 .. N'Last);
   end Track;
   procedure Check (Status : Num) is
   begin
      if Status < 0 then
         raise Error_Status;
      end if;
   end Check;
   function Read (Msg : Ptr; Kind : C.char := 's') return String is
      P : aliased CS.chars_ptr := CS.Null_Ptr;
   begin
      if Message_Read_Basic (Msg, Kind, P'Address) <= 0 or else P = CS.Null_Ptr or else CS.Strlen (P) > 512 then
         raise Error_Status;
      end if;
      return CS.Value (P);
   end Read;
   procedure String_Value (Msg : Ptr; Value : String; Kind : C.char := 's') is
      Data : constant Str := Z (Value);
   begin
      Check (Message_Append_Basic (Msg, Kind, Data'Address));
   end String_Value;
   procedure Start (Msg : Ptr; Kind : C.char; Types : String) is
   begin
      Check (Message_Open_Container (Msg, Kind, Z (Types)));
   end Start;
   procedure Finish (Msg : Ptr) is
   begin
      Check (Message_Close_Container (Msg));
   end Finish;
   procedure Write_Properties (Msg : Ptr; Iface, Name : String; Changed : Boolean := False) is
      All_Keys : constant Boolean := Name = "";
      Found : Boolean := False;
      procedure Key (K, Signature : String) is
      begin
         if All_Keys then
            Start (Msg, 'e', "sv");
            String_Value (Msg, K);
         end if;
         Start (Msg, 'v', Signature);
         Found := True;
      end Key;
      procedure End_Key is
      begin
         Finish (Msg);
         if All_Keys then
            Finish (Msg);
         end if;
      end End_Key;
      procedure Flag (K : String; On : Boolean) is
         Value : constant Num := Boolean'Pos (On);
      begin
         if All_Keys or else Name = K then
            Key (K, "b");
            Check (Message_Append_Basic (Msg, 'b', Value'Address));
            End_Key;
         end if;
      end Flag;
      procedure Label (K, Value : String) is
      begin
         if All_Keys or else Name = K then
            Key (K, "s");
            String_Value (Msg, Value);
            End_Key;
         end if;
      end Label;
      procedure Level (K : String; Value : Long_Float) is
      begin
         if All_Keys or else Name = K then
            Key (K, "d");
            Check (Message_Append_Basic (Msg, 'd', Value'Address));
            End_Key;
         end if;
      end Level;
      procedure Metadata is
         procedure Pair (K, Value : String; Kind : C.char := 's') is
         begin
            if Value = "" then
               return;
            end if;
            Start (Msg, 'e', "sv");
            String_Value (Msg, K);
            Start (Msg, 'v', (if K = "xesam:artist" then "as" else String'(1 => Character (Kind))));
            if K = "xesam:artist" then
               Start (Msg, 'a', "s");
            end if;
            String_Value (Msg, Value, Kind);
            if K = "xesam:artist" then
               Finish (Msg);
            end if;
            Finish (Msg);
            Finish (Msg);
         end Pair;
      begin
         Key ("Metadata", "a{sv}");
         Start (Msg, 'a', "{sv}");
         if Current.State /= Stopped then
            Pair ("mpris:trackid", Track, 'o');
            Pair ("xesam:title", S (Current.Title));
            Pair ("xesam:album", S (Current.Album));
            Pair ("xesam:artist", S (Current.Artist));
            if Current.Length > 0 then
               Start (Msg, 'e', "sv");
               String_Value (Msg, "mpris:length");
               Start (Msg, 'v', "x");
               Check (Message_Append_Basic (Msg, 'x', Current.Length'Address));
               Finish (Msg);
               Finish (Msg);
            end if;
         end if;
         Finish (Msg);
         End_Key;
      end Metadata;
   begin
      if All_Keys then
         Start (Msg, 'a', "{sv}");
      end if;
      if Iface = Tray then
         Label ("Category", "ApplicationStatus");
         Label ("Id", S (Current.Name));
         Label ("Title", S (Current.App));
         Label ("Status", (if Current.State = Stopped then "Passive" else "Active"));
         Label ("IconName", S (Current.Desktop));
         Flag ("ItemIsMenu", False);
         if All_Keys or else Name = "Menu" then
            Key ("Menu", "o");
            String_Value (Msg, Menu_Path, 'o');
            End_Key;
         end if;
      elsif Iface = Menu_API then
         Label ("TextDirection", "ltr");
         Label ("Status", "normal");
         if All_Keys or else Name = "Version" then
            declare
               Version : constant Num := 3;
            begin
               Key ("Version", "u");
               Check (Message_Append_Basic (Msg, 'u', Version'Address));
               End_Key;
            end;
         end if;
      elsif Iface = Root then
         Flag ("CanQuit", True);
         Flag ("CanRaise", True);
         Flag ("HasTrackList", False);
         Label ("Identity", S (Current.App));
         Label ("DesktopEntry", S (Current.Desktop));
         for I in 1 .. 2 loop
            declare
               K : constant String := (if I = 1 then "SupportedUriSchemes" else "SupportedMimeTypes");
            begin
               if All_Keys or else Name = K then
                  Key (K, "as");
                  Start (Msg, 'a', "s");
                  Finish (Msg);
                  End_Key;
               end if;
            end;
         end loop;
      elsif Iface = Player then
         Label ("PlaybackStatus", (case Current.State is
                  when Stopped => "Stopped", when Playing => "Playing", when Paused => "Paused"));
         Level ("Volume", Current.Volume);
         Level ("Rate", Current.Rate);
         Level ("MinimumRate", Current.Minimum_Rate);
         Level ("MaximumRate", Current.Maximum_Rate);
         Flag ("CanControl", True);
         Flag ("CanGoNext", Current.Has_Next);
         Flag ("CanGoPrevious", Current.Has_Previous);
         Flag ("CanPlay", Current.Can_Play);
         Flag ("CanPause", Current.State /= Stopped and then Current.Seekable);
         Flag ("CanSeek", Current.Seekable);
         if not Changed and then (All_Keys or else Name = "Position") then
            Key ("Position", "x");
            Check (Message_Append_Basic (Msg, 'x', Current.Position'Address));
            End_Key;
         end if;
         if All_Keys or else Name = "Metadata" then
            Metadata;
         end if;
      end if;
      if All_Keys then
         Finish (Msg);
      end if;
      if not Found then
         raise Error_Status;
      end if;
   end Write_Properties;
   XML : constant String :=
     "<node>" &
     "<interface name='org.freedesktop.DBus.Introspectable'>" &
     "<method name='Introspect'>" &
     "<arg type='s' direction='out'/>" &
     "</method>" &
     "</interface>" &
     "<interface name='org.freedesktop.DBus.Properties'>" &
     "<method name='Get'>" &
     "<arg type='s' direction='in'/>" &
     "<arg type='s' direction='in'/>" &
     "<arg type='v' direction='out'/>" &
     "</method>" &
     "<method name='GetAll'>" &
     "<arg type='s' direction='in'/>" &
     "<arg type='a{sv}' direction='out'/>" &
     "</method>" &
     "<method name='Set'>" &
     "<arg type='s' direction='in'/>" &
     "<arg type='s' direction='in'/>" &
     "<arg type='v' direction='in'/>" &
     "</method>" &
     "</interface>" &
     "<interface name='org.mpris.MediaPlayer2'>" &
     "<method name='Raise'>" &
     "</method>" &
     "<method name='Quit'>" &
     "</method>" &
     "<property name='CanQuit' type='b' access='read'/>" &
     "<property name='CanRaise' type='b' access='read'/>" &
     "<property name='HasTrackList' type='b' access='read'/>" &
     "<property name='Identity' type='s' access='read'/>" &
     "<property name='DesktopEntry' type='s' access='read'/>" &
     "<property name='SupportedUriSchemes' type='as' access='read'/>" &
     "<property name='SupportedMimeTypes' type='as' access='read'/>" &
     "</interface>" &
     "<interface name='org.mpris.MediaPlayer2.Player'>" &
     "<method name='Play'>" &
     "</method>" &
     "<method name='Pause'>" &
     "</method>" &
     "<method name='PlayPause'>" &
     "</method>" &
     "<method name='Next'>" &
     "</method>" &
     "<method name='Previous'>" &
     "</method>" &
     "<method name='Stop'>" &
     "</method>" &
     "<method name='Seek'>" &
     "<arg type='x' direction='in'/>" &
     "</method>" &
     "<method name='SetPosition'>" &
     "<arg type='o' direction='in'/>" &
     "<arg type='x' direction='in'/>" &
     "</method>" &
     "<property name='PlaybackStatus' type='s' access='read'/>" &
     "<property name='Metadata' type='a{sv}' access='read'/>" &
     "<property name='Position' type='x' access='read'/>" &
     "<property name='Rate' type='d' access='readwrite'/>" &
     "<property name='Volume' type='d' access='readwrite'/>" &
     "<property name='MaximumRate' type='d' access='read'/>" &
     "<property name='MinimumRate' type='d' access='read'/>" &
     "<property name='CanControl' type='b' access='read'/>" &
     "<property name='CanPlay' type='b' access='read'/>" &
     "<property name='CanPause' type='b' access='read'/>" &
     "<property name='CanSeek' type='b' access='read'/>" &
     "<property name='CanGoNext' type='b' access='read'/>" &
     "<property name='CanGoPrevious' type='b' access='read'/>" &
     "</interface>" &
     "</node>";
   procedure Release (Msg : in out Ptr) is
   begin
      if Msg /= Nil then
         Msg := Message_Unref (Msg);
      end if;
   end Release;
   procedure Register_Icon is
      Msg : Ptr := Nil;
   begin
      Check (New_Call (Bus, Msg, Z (Watcher), Z (Watcher_Path), Z (Watcher), Z ("RegisterStatusNotifierItem")));
      Check (No_Reply (Msg, 0));
      String_Value (Msg, Tray_Path);
      Check (Send (Bus, Msg, Nil));
      Release (Msg);
   exception
      when Error_Status => Release (Msg);
   end Register_Icon;

   procedure Number (Msg : Ptr; N : Num; Kind : C.char := 'i') is
   begin
      Check (Message_Append_Basic (Msg, Kind, N'Address));
   end Number;
   function Index (Msg : Ptr) return Num is
      Value : aliased Num := 0;
   begin
      if Message_Read_Basic (Msg, 'i', Value'Address) <= 0 or else Value not in 0 .. 5 then
         raise Error_Status;
      end if;
      return Value;
   end Index;
   procedure Menu (Msg : Ptr; ID : Num) is
   begin
      Start (Msg, 'r', "ia{sv}av");
      Number (Msg, ID);
      Start (Msg, 'a', "{sv}");
      Start (Msg, 'e', "sv");
      String_Value (Msg, (if ID = 0 then "children-display" else "label"));
      Start (Msg, 'v', "s");
      String_Value (Msg, (if ID = 0 then "submenu" else S (Current.Menu (Integer (ID)))));
      Finish (Msg);
      Finish (Msg);
      Finish (Msg);
      Start (Msg, 'a', "v");
      if ID = 0 then
         for I in Current.Menu'Range loop
            Start (Msg, 'v', "(ia{sv}av)");
            Menu (Msg, Num (I));
            Finish (Msg);
         end loop;
      end if;
      Finish (Msg);
      Finish (Msg);
   end Menu;
   function Receive (Msg, Data, Error : Ptr) return Num is
      pragma Unreferenced (Data, Error);
      Reply : Ptr := Nil;
      function Value (P : CS.chars_ptr) return String is (if P = CS.Null_Ptr then "" else CS.Value (P));
      Candidate : Event;
   begin
      declare
         Iface : constant String := Value (Message_Get_Interface (Msg));
         Method : constant String := Value (Message_Get_Member (Msg));
         Path : constant String := Value (Get_Path (Msg));
      begin
         Check (Message_New_Method_Return (Msg, Reply));
         if Iface = Menu_API and then Path = Menu_Path then
            if Method = "GetLayout" then
               Number (Reply, 1, 'u');
               Menu (Reply, Index (Msg));
            elsif Method = "AboutToShow" then
               Number (Reply, 0, 'b');
            elsif Method = "Event" then
               declare
                  ID : constant Num := Index (Msg);
                  Commands : constant array (1 .. 5) of Request := [Show, Browse, Toggle, Next, Quit];
               begin
                  if Read (Msg) = "clicked" and then ID > 0 and then Skip (Msg, Z ("vu")) > 0 then
                     Candidate.Action := Commands (Integer (ID));
                  end if;
               end;
            else
               raise Error_Status;
            end if;
         elsif Iface = Tray and then Path = Tray_Path then
            if Method in "Activate" | "ContextMenu" then
               Candidate.Action := Show;
            elsif Method = "SecondaryActivate" then
               Candidate.Action := Toggle;
            else
               raise Error_Status;
            end if;
         elsif Iface = Properties then
            declare
               Target : constant String := Read (Msg);
               K : constant String := (if Method = "GetAll" then "" else Read (Msg));
            begin
               if (Path = Menu_Path and then Target /= Menu_API) or else (Path = Tray_Path and then Target /= Tray)
                 or else (Path = Object and then Target not in Root | Player)
               then
                  raise Error_Status;
               elsif Method = "GetAll" or else (Method = "Get" and then K /= "") then
                  Write_Properties (Reply, Target, K);
               elsif Method = "Set" and then Target = Player and then K in "Volume" | "Rate" then
                  if Message_Enter_Container (Msg, 'v', Z ("d")) <= 0
                    or else Message_Read_Basic (Msg, 'd', Candidate.Level'Address) <= 0
                    or else not Candidate.Level'Valid
                  then
                     raise Error_Status;
                  end if;
                  if K = "Volume" then
                     Candidate.Level := Long_Float'Max (0.0, Long_Float'Min (1.0, Candidate.Level));
                     Candidate.Action := Set_Volume;
                  elsif Candidate.Level = 0.0 then
                     --  MPRIS treats zero as a pause request. Keep the configured rate for resume.
                     Candidate.Action := Pause;
                  elsif Candidate.Level in Current.Minimum_Rate .. Current.Maximum_Rate then
                     Candidate.Action := Set_Rate;
                  else
                     raise Error_Status;
                  end if;
               else
                  raise Error_Status;
               end if;
            end;
         elsif Iface = "org.freedesktop.DBus.Introspectable" and then Method = "Introspect" then
            String_Value (Reply, (if Path = Object then XML else
                          "<node><interface name='" & (if Path = Tray_Path then Tray else Menu_API)
                          & "'/></node>"));
         elsif Path /= Object then
            raise Error_Status;
         elsif Iface = Root and then Method in "Raise" | "Quit" then
            Candidate.Action := (if Method = "Raise" then Show else Quit);
         elsif Iface = Player then
            if Method in "Seek" | "SetPosition" then
               if Method = "SetPosition" and then Read (Msg, 'o') /= Track then
                  Candidate.Action := None;
               elsif Message_Read_Basic (Msg, 'x', Candidate.Microseconds'Address) <= 0 then
                  raise Error_Status;
               elsif Current.Seekable then
                  Candidate.Action := (if Method = "Seek" then Seek else Set_Position);
               end if;
            elsif Method = "PlayPause" then
               Candidate.Action := Toggle;
            elsif Method in "Play" | "Pause" | "Next" | "Previous" | "Stop" then
               Candidate.Action := Request'Value (Method);
            else
               raise Error_Status;
            end if;
         else
            raise Error_Status;
         end if;
      end;
      Check (Send (Bus, Reply, Nil));
      Pending := Candidate;
      Release (Reply);
      return 1;
   exception
      when others =>
         Release (Reply);
         return -22;
   end Receive;

   procedure Notify (Jump : Boolean) is
      Msg : Ptr := Nil;
   begin
      if Jump then
         Check (Message_New_Signal (Bus, Msg, Z (Object), Z (Player), Z ("Seeked")));
         Check (Message_Append_Basic (Msg, 'x', Current.Position'Address));
      else
         Check (Message_New_Signal (Bus, Msg, Z (Object), Z (Properties), Z ("PropertiesChanged")));
         String_Value (Msg, Player);
         Write_Properties (Msg, Player, "", True);
         Start (Msg, 'a', "s");
         Finish (Msg);
      end if;
      Check (Send (Bus, Msg, Nil));
      Release (Msg);
   exception
      when others =>
         Release (Msg);
         raise;
   end Notify;

   Failed : Boolean := False;
   procedure Poll (Enabled : Boolean; State : Snapshot; Item : out Event; Available : out Boolean) is
      Position : constant Long_Long_Integer := Current.Position;
      Old : constant Natural := Current.Generation;
   begin
      Item := (others => <>);
      Available := False;
      if not Enabled then
         if Bus /= Nil then
            Bus := Flush_Close_Unref (Bus);
         end if;
         Failed := False;
         Current := (others => <>);
         return;
      elsif Failed then
         return;
      elsif Bus = Nil then
         Check (Open_User (Bus));
         Check (Add_Object (Bus, Nil, Z (Object), Receive'Access, Nil));
         Check (Add_Object (Bus, Nil, Z (Tray_Path), Receive'Access, Nil));
         Check (Add_Object (Bus, Nil, Z (Menu_Path), Receive'Access, Nil));
         Check (Request_Name (Bus, Z (Root & "." & S (State.Name)), 0));
         Register_Icon;
      end if;
      Current.Position := State.Position;
      if State /= Current then
         if State.State /= Current.State then
            declare
               Msg : Ptr := Nil;
            begin
               Check (Message_New_Signal (Bus, Msg, Z (Tray_Path), Z (Tray), Z ("NewStatus")));
               String_Value (Msg, (if State.State = Stopped then "Passive" else "Active"));
               Check (Send (Bus, Msg, Nil));
               Release (Msg);
            exception
               when others =>
                  Release (Msg);
                  raise;
            end;
         end if;
         Current := State;
         Notify (False);
      end if;
      if State.Generation = Old and then (State.Position < Position or else State.Position - Position > 500_000) then
         Notify (True);
      end if;
      Pending := (others => <>);
      for I in 1 .. 16 loop
         declare
            Status : constant Num := Process (Bus, Nil);
         begin
            Check (Status);
            exit when Status = 0 or else Pending.Action /= None;
         end;
      end loop;
      Available := True;
      Item := Pending;
   exception
      when others =>
         if Bus /= Nil then
            Bus := Flush_Close_Unref (Bus);
         end if;
         Failed := True;
         Available := False;
   end Poll;
end Hostkit.Media.Mpris;
