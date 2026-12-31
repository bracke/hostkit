with Interfaces.C;
with Hostkit.Media.Commands;
with Ada.Strings.Unbounded;
with Ada.Strings.UTF_Encoding.Wide_Strings;
package body Hostkit.Media.Native is
   package C renames Interfaces.C;
   subtype Ptr is System.Address;
   Nil : constant Ptr := System.Null_Address;
   use type Ptr, C.unsigned_char, C.double;
   function Class (Name : C.char_array) return Ptr
     with Import, Convention => C, External_Name => "objc_getClass";
   function Selector (Name : C.char_array) return Ptr
     with Import, Convention => C, External_Name => "sel_registerName";
   function Sel (Name : String) return Ptr is (Selector (C.To_C (Name)));
   function Obj (Name : String) return Ptr is (Class (C.To_C (Name)));
   function Make (Base : Ptr; Name : C.char_array; Extra : C.size_t) return Ptr
     with Import, Convention => C, External_Name => "objc_allocateClassPair";
   procedure Register (Kind : Ptr)
     with Import, Convention => C, External_Name => "objc_registerClassPair";
   function Install (Kind, Name, Handler : Ptr; Types : C.char_array) return C.unsigned_char
     with Import, Convention => C, External_Name => "class_addMethod";
   function Get (Self, Key : Ptr) return Ptr
     with Import, Convention => C, External_Name => "objc_msgSend";
   procedure Set (Self, Key, Value : Ptr)
     with Import, Convention => C, External_Name => "objc_msgSend";
   procedure Send (Self, Key : Ptr)
     with Import, Convention => C, External_Name => "objc_msgSend";
   procedure Pair (Self, Key, First, Second : Ptr)
     with Import, Convention => C, External_Name => "objc_msgSend";
   procedure Enable (Self, Key : Ptr; Value : C.unsigned_char)
     with Import, Convention => C, External_Name => "objc_msgSend";
   procedure Integer_Arg (Self, Key : Ptr; Value : C.long)
     with Import, Convention => C, External_Name => "objc_msgSend";
   function With_Number (Self, Key : Ptr; N : C.double) return Ptr
     with Import, Convention => C, External_Name => "objc_msgSend";
   function Seconds (Self, Key : Ptr) return C.double
     with Import, Convention => C, External_Name => "objc_msgSend";
   --  MPChangePlaybackRateCommandEvent returns a float, unlike positionTime.
   function Multiplier (Self, Key : Ptr) return C.C_float
     with Import, Convention => C, External_Name => "objc_msgSend";
   function String_Object (Self, Key : Ptr; S : C.char_array) return Ptr
     with Import, Convention => C, External_Name => "objc_msgSend";
   --  NSString takes UTF-8 bytes. U+266B is outside the range of Character.
   Tray_Title : constant String :=
     Ada.Strings.UTF_Encoding.Wide_Strings.Encode (Wide_String'(1 => Wide_Character'Val (16#266B#)));
   function Label (Value : String) return Ptr is
     (String_Object (Obj ("NSString"), Sel ("stringWithUTF8String:"), C.To_C (Value)));
   function Number (Value : C.double) return Ptr is
     (With_Number (Obj ("NSNumber"), Sel ("numberWithDouble:"), Value));
   function Menu_Item (Self, Key, Title, Action, Shortcut : Ptr) return Ptr
     with Import, Convention => C, External_Name => "objc_msgSend";
   Title : Ptr with Import, Convention => C, External_Name => "MPMediaItemPropertyTitle";
   Artist : Ptr with Import, Convention => C, External_Name => "MPMediaItemPropertyArtist";
   Album : Ptr with Import, Convention => C, External_Name => "MPMediaItemPropertyAlbumTitle";
   Duration_Key : Ptr with Import, Convention => C, External_Name => "MPMediaItemPropertyPlaybackDuration";
   Elapsed : Ptr with Import, Convention => C, External_Name => "MPNowPlayingInfoPropertyElapsedPlaybackTime";
   Rate : Ptr with Import, Convention => C, External_Name => "MPNowPlayingInfoPropertyPlaybackRate";

   Target, Tray, Center : Ptr := Nil;
   Previous_State : Snapshot;
   Active : Boolean := False;
   Actions : constant array (1 .. 8) of Request := [Play, Pause, Stop, Next, Previous, Toggle, Set_Position, Set_Rate];
   Buttons : array (Actions'Range) of Ptr := [others => Nil];
   Menu_Actions : constant array (1 .. 5) of Request := [Show, Browse, Toggle, Next, Quit];
   Menu_Items : array (Menu_Actions'Range) of Ptr := [others => Nil];
   function Remote (Self, Method, Message : Ptr) return C.long with Convention => C;
   function Remote (Self, Method, Message : Ptr) return C.long is
      pragma Unreferenced (Self, Method);
      Source : constant Ptr := Get (Message, Sel ("command"));
      Item : Event;
   begin
      for I in Buttons'Range loop
         if Source = Buttons (I) then
            if Actions (I) = Set_Position then
               Item.Microseconds := Long_Long_Integer (Seconds (Message, Sel ("positionTime")) * 1.0E6);
            elsif Actions (I) = Set_Rate then
               Item.Level := Long_Float (Multiplier (Message, Sel ("playbackRate")));
            end if;
            Item.Action := Actions (I);
            Commands.Inbox.Post (Item);
            return 0;
         end if;
      end loop;
      return 200;
   exception
      when others => return 200;
   end Remote;
   procedure Menu_Click (Self, Method, Sender : Ptr) with Convention => C;
   procedure Menu_Click (Self, Method, Sender : Ptr) is
      pragma Unreferenced (Self, Method);
   begin
      for I in Menu_Items'Range loop
         if Sender = Menu_Items (I) then
            Commands.Inbox.Post ((Action => Menu_Actions (I), others => <>));
         end if;
      end loop;
   exception
      when Commands.Queue_Full => null;
   end Menu_Click;

   procedure Connect (App : Text) is
      Kind, Menu : Ptr;
   begin
      Commands.Inbox.Clear;
      Center := Get (Obj ("MPNowPlayingInfoCenter"), Sel ("defaultCenter"));
      if Center = Nil then
         return;
      end if;
      if Target = Nil then
         Kind := Make (Obj ("NSObject"), C.To_C ("HostkitRemoteCommands"), 0);
         if Kind = Nil or else Install (Kind, Sel ("handle:"), Remote'Address, C.To_C ("q@:@")) = 0
           or else Install (Kind, Sel ("choose:"), Menu_Click'Address, C.To_C ("v@:@")) = 0
         then
            return;
         end if;
         Register (Kind);
         Target := Get (Kind, Sel ("new"));
      end if;
      for I in Buttons'Range loop
         Buttons (I) := Get (Get (Obj ("MPRemoteCommandCenter"), Sel ("sharedCommandCenter")),
                            Sel (case I is
                                   when 1 => "playCommand", when 2 => "pauseCommand", when 3 => "stopCommand",
                                   when 4 => "nextTrackCommand", when 5 => "previousTrackCommand",
                                   when 6 => "togglePlayPauseCommand", when 7 => "changePlaybackPositionCommand",
                                   when 8 => "changePlaybackRateCommand"));
         Pair (Buttons (I), Sel ("addTarget:action:"), Target, Sel ("handle:"));
      end loop;
      Tray := With_Number (Get (Obj ("NSStatusBar"), Sel ("systemStatusBar")), Sel ("statusItemWithLength:"), -1.0);
      Set (Get (Tray, Sel ("button")), Sel ("setTitle:"), Label (Tray_Title));
      Menu := Get (Obj ("NSMenu"), Sel ("new"));
      for I in Menu_Items'Range loop
         Menu_Items (I) := Menu_Item (Menu, Sel ("addItemWithTitle:action:keyEquivalent:"),
                                      Label (Ada.Strings.Unbounded.To_String (App)),
                                      Sel ("choose:"), Label (""));
         Set (Menu_Items (I), Sel ("setTarget:"), Target);
      end loop;
      Set (Tray, Sel ("setMenu:"), Menu);
      Send (Menu, Sel ("release"));
      Active := True;
   end Connect;

   --  MediaPlayer takes a discrete list. Include both bounds, quarter-speed
   --  steps and the current application selection in ascending order.
   procedure Rates (Button : Ptr; State : Snapshot) is
      Values : constant Ptr := Get (Obj ("NSMutableArray"), Sel ("array"));
      Last : Long_Float := 0.0;
      procedure Add (Value : Long_Float) is
      begin
         if Value > Last and then Value in State.Minimum_Rate .. State.Maximum_Rate then
            Set (Values, Sel ("addObject:"), Number (C.double (Value)));
            Last := Value;
         end if;
      end Add;
   begin
      Add (State.Minimum_Rate);
      for I in 1 .. 16 loop
         if State.Rate < Long_Float (I) / 4.0 then
            Add (State.Rate);
         end if;
         Add (Long_Float (I) / 4.0);
      end loop;
      Add (State.Rate);
      Add (State.Maximum_Rate);
      Set (Button, Sel ("setSupportedPlaybackRates:"), Values);
   end Rates;

   procedure Publish (State : Snapshot) is
      use Ada.Strings.Unbounded;
      Info : constant Ptr := Get (Obj ("NSMutableDictionary"), Sel ("dictionary"));
      procedure Put (Key, Value : Ptr) is
      begin
         if Key /= Nil and then Value /= Nil then
            Pair (Info, Sel ("setObject:forKey:"), Value, Key);
         end if;
      end Put;
   begin
      for I in Menu_Items'Range loop
         Set (Menu_Items (I), Sel ("setTitle:"), Label (To_String (State.Menu (I))));
      end loop;
      for I in Buttons'Range loop
         if Actions (I) = Set_Rate then
            Rates (Buttons (I), State);
         end if;
         Enable (Buttons (I), Sel ("setEnabled:"), Boolean'Pos
           (case Actions (I) is when Play | Toggle => State.Can_Play, when Next => State.Has_Next,
             when Previous => State.Has_Previous, when Set_Position => State.Seekable,
             when Set_Rate => State.Minimum_Rate < State.Maximum_Rate,
             when others => State.State /= Stopped));
      end loop;
      Put (Title, Label (To_String (State.Title)));
      Put (Album, Label (To_String (State.Album)));
      Put (Artist, Label (To_String (State.Artist)));
      Put (Elapsed, Number (C.double (State.Position) / 1.0E6));
      Put (Duration_Key, Number (C.double (State.Length) / 1.0E6));
      Put (Rate, Number (if State.State = Playing then C.double (State.Rate) else 0.0));
      Set (Center, Sel ("setNowPlayingInfo:"), Info);
      Integer_Arg (Center, Sel ("setPlaybackState:"), (case State.State is
                     when Playing => 1, when Paused => 2, when Stopped => 3));
   end Publish;

   procedure Poll (Enabled : Boolean; State : Snapshot; Item : out Event; Available : out Boolean) is
      Pool : constant Ptr := Get (Obj ("NSAutoreleasePool"), Sel ("new"));
      Refresh : constant Boolean := not Active or else Previous_State.Generation /= State.Generation
        or else Previous_State.State /= State.State or else Previous_State.Menu /= State.Menu
        or else Previous_State.Rate /= State.Rate
        or else Previous_State.Minimum_Rate /= State.Minimum_Rate
        or else Previous_State.Maximum_Rate /= State.Maximum_Rate
        or else Previous_State.Has_Next /= State.Has_Next or else Previous_State.Has_Previous /= State.Has_Previous
        or else Previous_State.Can_Play /= State.Can_Play
          or else abs (Previous_State.Position - State.Position) >= 500_000;
   begin
      Item := (others => <>);
      if Enabled then
         if not Active then
            Connect (State.App);
         end if;
         if Active and then Refresh then
            Publish (State);
            Previous_State := State;
         end if;
         Commands.Inbox.Take (State, Item);
      elsif Active then
         for Button of Buttons loop
            Set (Button, Sel ("removeTarget:"), Target);
         end loop;
         Set (Center, Sel ("setNowPlayingInfo:"), Nil);
         Integer_Arg (Center, Sel ("setPlaybackState:"), 3);
         Set (Get (Obj ("NSStatusBar"), Sel ("systemStatusBar")), Sel ("removeStatusItem:"), Tray);
         Previous_State := (others => <>);
         Active := False;
         Commands.Inbox.Clear;
      end if;
      Available := Active;
      Send (Pool, Sel ("drain"));
   end Poll;
end Hostkit.Media.Native;
