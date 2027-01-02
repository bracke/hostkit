with Ada.Calendar;
with Interfaces.C.Strings;
with System;

--  Linux: the Secret Service (org.freedesktop.secrets) on the session bus,
--  through sd-bus. A session with the "plain" algorithm carries the secret:
--  the session bus is the user's own, as libsecret's default is. An item is
--  found by the attributes service and account, kept in the default
--  collection, and unlocked through the service's own prompt when locked.
package body Hostkit.Secrets is
   pragma Linker_Options ("-l:libsystemd.so.0");

   package C renames Interfaces.C;
   package CS renames C.Strings;
   use type C.int, C.size_t, System.Address, CS.chars_ptr;
   use Ada.Strings.Unbounded;

   subtype Ptr is System.Address;
   Nil : constant Ptr := System.Null_Address;

   type Bus_Error is record
      Name, Message : CS.chars_ptr := CS.Null_Ptr;
      Need_Free : C.int := 0;
   end record with Convention => C;

   type Handler is access function (Msg, Data, Error : Ptr) return C.int with Convention => C;

   function Open_User (Bus : out Ptr) return C.int
     with Import, Convention => C, External_Name => "sd_bus_open_user";
   function Flush_Close_Unref (Bus : Ptr) return Ptr
     with Import, Convention => C, External_Name => "sd_bus_flush_close_unref";
   function New_Call (Bus : Ptr; Msg : out Ptr; Dest, Path, Iface, Member : Ptr) return C.int
     with Import, Convention => C, External_Name => "sd_bus_message_new_method_call";
   function Call (Bus, Msg : Ptr; Usec : Interfaces.Unsigned_64; Error : access Bus_Error; Reply : out Ptr)
     return C.int with Import, Convention => C, External_Name => "sd_bus_call";
   function Message_Unref (Msg : Ptr) return Ptr
     with Import, Convention => C, External_Name => "sd_bus_message_unref";
   function Append_Basic (Msg : Ptr; Kind : C.char; Data : Ptr) return C.int
     with Import, Convention => C, External_Name => "sd_bus_message_append_basic";
   function Append_Array (Msg : Ptr; Kind : C.char; Data : Ptr; Size : C.size_t) return C.int
     with Import, Convention => C, External_Name => "sd_bus_message_append_array";
   function Open_Container (Msg : Ptr; Kind : C.char; Types : Ptr) return C.int
     with Import, Convention => C, External_Name => "sd_bus_message_open_container";
   function Close_Container (Msg : Ptr) return C.int
     with Import, Convention => C, External_Name => "sd_bus_message_close_container";
   function Enter_Container (Msg : Ptr; Kind : C.char; Types : Ptr) return C.int
     with Import, Convention => C, External_Name => "sd_bus_message_enter_container";
   function Exit_Container (Msg : Ptr) return C.int
     with Import, Convention => C, External_Name => "sd_bus_message_exit_container";
   function Read_Basic (Msg : Ptr; Kind : C.char; Data : Ptr) return C.int
     with Import, Convention => C, External_Name => "sd_bus_message_read_basic";
   function Read_Array (Msg : Ptr; Kind : C.char; Data : out Ptr; Size : out C.size_t) return C.int
     with Import, Convention => C, External_Name => "sd_bus_message_read_array";
   function Skip (Msg : Ptr; Types : Ptr) return C.int
     with Import, Convention => C, External_Name => "sd_bus_message_skip";
   procedure Error_Free (Error : access Bus_Error)
     with Import, Convention => C, External_Name => "sd_bus_error_free";
   function Match_Signal (Bus : Ptr; Slot : out Ptr; Sender, Path, Iface, Member : Ptr; Callback : Handler;
                          Data : Ptr) return C.int
     with Import, Convention => C, External_Name => "sd_bus_match_signal";
   function Slot_Unref (Slot : Ptr) return Ptr
     with Import, Convention => C, External_Name => "sd_bus_slot_unref";
   function Process (Bus : Ptr; Reply : Ptr) return C.int
     with Import, Convention => C, External_Name => "sd_bus_process";
   function Wait (Bus : Ptr; Usec : Interfaces.Unsigned_64) return C.int
     with Import, Convention => C, External_Name => "sd_bus_wait";

   Destination : constant String := "org.freedesktop.secrets";
   Service_Path : constant String := "/org/freedesktop/secrets";
   Default_Collection : constant String := "/org/freedesktop/secrets/aliases/default";
   Service_API : constant String := "org.freedesktop.Secret.Service";
   Collection_API : constant String := "org.freedesktop.Secret.Collection";
   Item_API : constant String := "org.freedesktop.Secret.Item";
   Prompt_API : constant String := "org.freedesktop.Secret.Prompt";
   Session_API : constant String := "org.freedesktop.Secret.Session";
   --  A call the keyring answers at once; a prompt has Max_Wait.
   Call_Usec : constant Interfaces.Unsigned_64 := 25_000_000;

   --  A fault, carrying what the caller is told.
   Stop : exception;
   Stopped_With : Outcome := Failed with Thread_Local_Storage;

   procedure Fail (Result : Outcome) is
   begin
      Stopped_With := Result;
      raise Stop;
   end Fail;

   procedure Check (Status : C.int) is
   begin
      if Status < 0 then
         Fail (Failed);
      end if;
   end Check;

   function Z (Value : String) return C.char_array is (C.To_C (Value));

   procedure Let_Go (Msg : in out Ptr) is
   begin
      Msg := Message_Unref (Msg);
   end Let_Go;

   procedure Let_Go_Slot (Slot : in out Ptr) is
   begin
      Slot := Slot_Unref (Slot);
   end Let_Go_Slot;

   --  A method call on the secret service, to be filled and sent.
   function Method (Bus : Ptr; Path, Iface, Member : String) return Ptr is
      D : aliased constant C.char_array := Z (Destination);
      P : aliased constant C.char_array := Z (Path);
      I : aliased constant C.char_array := Z (Iface);
      M : aliased constant C.char_array := Z (Member);
      Msg : Ptr := Nil;
   begin
      Check (New_Call (Bus, Msg, D'Address, P'Address, I'Address, M'Address));
      return Msg;
   end Method;

   procedure Put (Msg : Ptr; Value : String; Kind : C.char := 's') is
      V : aliased constant C.char_array := Z (Value);
   begin
      Check (Append_Basic (Msg, Kind, V'Address));
   end Put;

   procedure Put_Bytes (Msg : Ptr; Value : String) is
   begin
      Check (Append_Array (Msg, 'y', (if Value'Length = 0 then Nil else Value (Value'First)'Address),
                           C.size_t (Value'Length)));
   end Put_Bytes;

   procedure Open (Msg : Ptr; Kind : C.char; Types : String) is
      T : aliased constant C.char_array := Z (Types);
   begin
      Check (Open_Container (Msg, Kind, T'Address));
   end Open;

   procedure Close (Msg : Ptr) is
   begin
      Check (Close_Container (Msg));
   end Close;

   procedure Enter (Msg : Ptr; Kind : C.char; Types : String) is
      T : aliased constant C.char_array := Z (Types);
   begin
      if Enter_Container (Msg, Kind, T'Address) <= 0 then
         Fail (Failed);
      end if;
   end Enter;

   procedure Leave (Msg : Ptr) is
   begin
      Check (Exit_Container (Msg));
   end Leave;

   procedure Skip_Over (Msg : Ptr; Types : String) is
      T : aliased constant C.char_array := Z (Types);
   begin
      Check (Skip (Msg, T'Address));
   end Skip_Over;

   --  An object path, string or the like read next; "" at the end of an
   --  array.
   function Get (Msg : Ptr; Kind : C.char := 'o') return String is
      P : aliased CS.chars_ptr := CS.Null_Ptr;
      Status : constant C.int := Read_Basic (Msg, Kind, P'Address);
   begin
      if Status = 0 then
         return "";
      elsif Status < 0 or else P = CS.Null_Ptr or else CS.Strlen (P) > 1_024 then
         Fail (Failed);
      end if;
      return CS.Value (P);
   end Get;

   --  Sends Msg (and lets it go), giving the reply; a D-Bus error becomes
   --  what it means here.
   function Send (Bus : Ptr; Msg : in out Ptr) return Ptr is
      Error : aliased Bus_Error;
      Reply : Ptr := Nil;
      Status : constant C.int := Call (Bus, Msg, Call_Usec, Error'Access, Reply);
   begin
      Msg := Message_Unref (Msg);
      if Status < 0 then
         declare
            Name : constant String := (if Error.Name = CS.Null_Ptr then "" else CS.Value (Error.Name));
         begin
            Error_Free (Error'Access);
            Fail (if Name in "org.freedesktop.DBus.Error.ServiceUnknown" | "org.freedesktop.DBus.Error.NameHasNoOwner"
                    | "org.freedesktop.DBus.Error.Spawn.ChildExited" | "org.freedesktop.DBus.Error.NoReply"
                  then Unavailable
                  elsif Name = "org.freedesktop.Secret.Error.NoSuchObject"
                    or else Name = "org.freedesktop.DBus.Error.UnknownObject"
                  then Unavailable
                  elsif Name = "org.freedesktop.Secret.Error.IsLocked" then Denied
                  else Failed);
         end;
      end if;
      return Reply;
   end Send;

   --  A call sent and its reply let go.
   procedure Send_Only (Bus : Ptr; Msg : in out Ptr) is
      Reply : Ptr := Send (Bus, Msg);
   begin
      Let_Go (Reply);
   end Send_Only;

   --  What a prompt's Completed signal said.
   type Prompt_State is record
      Completed, Dismissed : Boolean := False;
   end record;

   function On_Completed (Msg, Data, Error : Ptr) return C.int with Convention => C;
   function On_Completed (Msg, Data, Error : Ptr) return C.int is
      pragma Unreferenced (Error);
      State : Prompt_State with Import, Address => Data;
      Value : aliased C.int := 1;
   begin
      if Read_Basic (Msg, 'b', Value'Address) <= 0 then
         Value := 1;
      end if;
      State.Dismissed := Value /= 0;
      State.Completed := True;
      return 0;
   end On_Completed;

   --  Shows the service's prompt at Path and waits for the user.
   procedure Run_Prompt (Bus : Ptr; Path : String) is
      use type Ada.Calendar.Time;
      State : aliased Prompt_State;
      P : aliased constant C.char_array := Z (Path);
      I : aliased constant C.char_array := Z (Prompt_API);
      M : aliased constant C.char_array := Z ("Completed");
      Slot : Ptr := Nil;
      Msg : Ptr;
      Deadline : constant Ada.Calendar.Time := Ada.Calendar.Clock + Duration (Max_Wait);
   begin
      if Path = "/" or else Path = "" then
         return;
      end if;
      Check (Match_Signal (Bus, Slot, Nil, P'Address, I'Address, M'Address, On_Completed'Access, State'Address));
      begin
         Msg := Method (Bus, Path, Prompt_API, "Prompt");
         Put (Msg, "");
         Send_Only (Bus, Msg);
         while not State.Completed loop
            declare
               Status : constant C.int := Process (Bus, Nil);
               Left : constant Duration := Deadline - Ada.Calendar.Clock;
            begin
               if Status < 0 or else Left <= 0.0 then
                  Fail (Denied);
               elsif Status = 0 and then Wait (Bus, Interfaces.Unsigned_64 (Left * 1_000_000.0)) < 0 then
                  Fail (Failed);
               end if;
            end;
         end loop;
      exception
         when others =>
            Let_Go_Slot (Slot);
            raise;
      end;
      Let_Go_Slot (Slot);
      if State.Dismissed then
         Fail (Denied);
      end if;
   end Run_Prompt;

   --  Unlocks the object at Path, asking the user when the service must.
   procedure Unlock (Bus : Ptr; Path : String) is
      Msg : Ptr := Method (Bus, Service_Path, Service_API, "Unlock");
      Reply : Ptr;
   begin
      Open (Msg, 'a', "o");
      Put (Msg, Path, 'o');
      Close (Msg);
      Reply := Send (Bus, Msg);
      declare
         Prompt : Unbounded_String;
      begin
         Skip_Over (Reply, "ao");
         Prompt := To_Unbounded_String (Get (Reply));
         Let_Go (Reply);
         Run_Prompt (Bus, To_String (Prompt));
      exception
         when others =>
            Let_Go (Reply);
            raise;
      end;
   end Unlock;

   --  A bus and a plain session on it, closed by Finish.
   type Connection is record
      Bus : Ptr := Nil;
      Session : Unbounded_String;
   end record;

   function Connect return Connection is
      Result : Connection;
      Msg : Ptr;
      Reply : Ptr;
   begin
      if Open_User (Result.Bus) < 0 then
         Result.Bus := Nil;
         Fail (Unavailable);
      end if;
      Msg := Method (Result.Bus, Service_Path, Service_API, "OpenSession");
      Put (Msg, "plain");
      Open (Msg, 'v', "s");
      Put (Msg, "");
      Close (Msg);
      Reply := Send (Result.Bus, Msg);
      begin
         Skip_Over (Reply, "v");
         Result.Session := To_Unbounded_String (Get (Reply));
      exception
         when others =>
            Let_Go (Reply);
            raise;
      end;
      Let_Go (Reply);
      return Result;
   exception
      when Stop =>
         if Result.Bus /= Nil then
            Result.Bus := Flush_Close_Unref (Result.Bus);
         end if;
         raise;
   end Connect;

   procedure Finish (Item : in out Connection) is
   begin
      if Item.Bus = Nil then
         return;
      end if;
      if Length (Item.Session) > 0 then
         begin
            declare
               Msg : Ptr := Method (Item.Bus, To_String (Item.Session), Session_API, "Close");
            begin
               Send_Only (Item.Bus, Msg);
            end;
         exception
            when Stop =>
               null;
         end;
      end if;
      Item.Bus := Flush_Close_Unref (Item.Bus);
   end Finish;

   procedure Put_Attributes (Msg : Ptr; Service, Account : String) is
      procedure Pair (Key, Value : String) is
      begin
         Open (Msg, 'e', "ss");
         Put (Msg, Key);
         Put (Msg, Value);
         Close (Msg);
      end Pair;
   begin
      Open (Msg, 'a', "{ss}");
      Pair ("xdg:schema", "org.freedesktop.Secret.Generic");
      Pair ("service", Service);
      Pair ("account", Account);
      Close (Msg);
   end Put_Attributes;

   --  The items kept under Service and Account, those unlocked first.
   type Item_Paths is array (1 .. 8) of Unbounded_String;
   procedure Search (Bus : Ptr; Service, Account : String; Items : out Item_Paths; Count : out Natural;
                     Unlocked : out Natural) is
      Msg : Ptr := Method (Bus, Service_Path, Service_API, "SearchItems");
      Reply : Ptr;
   begin
      Items := [others => Null_Unbounded_String];
      Count := 0;
      Unlocked := 0;
      Put_Attributes (Msg, Service, Account);
      Reply := Send (Bus, Msg);
      begin
         for List in 1 .. 2 loop
            Enter (Reply, 'a', "o");
            loop
               declare
                  Path : constant String := Get (Reply);
               begin
                  exit when Path = "";
                  if Count < Items'Last then
                     Count := Count + 1;
                     Items (Count) := To_Unbounded_String (Path);
                  end if;
               end;
            end loop;
            Leave (Reply);
            if List = 1 then
               Unlocked := Count;
            end if;
         end loop;
      exception
         when others =>
            Let_Go (Reply);
            raise;
      end;
      Let_Go (Reply);
   end Search;

   function Available return Boolean is
      Item : Connection;
   begin
      Item := Connect;
      Finish (Item);
      return True;
   exception
      when Stop =>
         return False;
   end Available;

   function Save (Service, Account, Secret : String; Label : String := "") return Outcome is
      Item : Connection;
      Msg, Reply : Ptr;
   begin
      if not Valid (Service, Account, Secret) or else Label'Length > Max_Name then
         return Failed;
      end if;
      Item := Connect;
      Unlock (Item.Bus, Default_Collection);
      Msg := Method (Item.Bus, Default_Collection, Collection_API, "CreateItem");
      Open (Msg, 'a', "{sv}");
      Open (Msg, 'e', "sv");
      Put (Msg, Item_API & ".Label");
      Open (Msg, 'v', "s");
      Put (Msg, (if Label = "" then Service else Label));
      Close (Msg);
      Close (Msg);
      Open (Msg, 'e', "sv");
      Put (Msg, Item_API & ".Attributes");
      Open (Msg, 'v', "a{ss}");
      Put_Attributes (Msg, Service, Account);
      Close (Msg);
      Close (Msg);
      Close (Msg);
      Open (Msg, 'r', "oayays");
      Put (Msg, To_String (Item.Session), 'o');
      Put_Bytes (Msg, "");
      Put_Bytes (Msg, Secret);
      Put (Msg, "text/plain");
      Close (Msg);
      declare
         Replace : aliased constant C.int := 1;
      begin
         Check (Append_Basic (Msg, 'b', Replace'Address));
      end;
      Reply := Send (Item.Bus, Msg);
      declare
         Prompt : Unbounded_String;
      begin
         Skip_Over (Reply, "o");
         Prompt := To_Unbounded_String (Get (Reply));
         Let_Go (Reply);
         Run_Prompt (Item.Bus, To_String (Prompt));
      exception
         when others =>
            Let_Go (Reply);
            raise;
      end;
      Finish (Item);
      return Done;
   exception
      when Stop =>
         Finish (Item);
         return Stopped_With;
   end Save;

   procedure Find
     (Service, Account : String;
      Secret : out Ada.Strings.Unbounded.Unbounded_String;
      Result : out Outcome)
   is
      Item : Connection;
      Items : Item_Paths;
      Count, Unlocked : Natural;
      Msg, Reply : Ptr;
   begin
      Secret := Null_Unbounded_String;
      if not Valid (Service, Account, "x") then
         Result := Failed;
         return;
      end if;
      Item := Connect;
      Search (Item.Bus, Service, Account, Items, Count, Unlocked);
      if Count = 0 then
         Finish (Item);
         Result := Not_Found;
         return;
      end if;
      if Unlocked = 0 then
         Unlock (Item.Bus, To_String (Items (1)));
      end if;
      Msg := Method (Item.Bus, To_String (Items (1)), Item_API, "GetSecret");
      Put (Msg, To_String (Item.Session), 'o');
      Reply := Send (Item.Bus, Msg);
      begin
         Enter (Reply, 'r', "oayays");
         Skip_Over (Reply, "oay");
         declare
            Data : Ptr;
            Size : C.size_t;
         begin
            Check (Read_Array (Reply, 'y', Data, Size));
            if Size > C.size_t (Max_Secret) then
               Fail (Failed);
            elsif Size > 0 then
               declare
                  Value : String (1 .. Natural (Size)) with Import, Address => Data;
               begin
                  Secret := To_Unbounded_String (Value);
               end;
            end if;
         end;
      exception
         when others =>
            Let_Go (Reply);
            raise;
      end;
      Let_Go (Reply);
      Finish (Item);
      Result := Done;
   exception
      when Stop =>
         Finish (Item);
         Secret := Null_Unbounded_String;
         Result := Stopped_With;
   end Find;

   function Forget (Service, Account : String) return Outcome is
      Item : Connection;
      Items : Item_Paths;
      Count, Unlocked : Natural;
   begin
      if not Valid (Service, Account, "x") then
         return Failed;
      end if;
      Item := Connect;
      Search (Item.Bus, Service, Account, Items, Count, Unlocked);
      for I in 1 .. Count loop
         if I > Unlocked then
            Unlock (Item.Bus, To_String (Items (I)));
         end if;
         declare
            Msg : Ptr := Method (Item.Bus, To_String (Items (I)), Item_API, "Delete");
            Reply : Ptr := Send (Item.Bus, Msg);
            Prompt : Unbounded_String;
         begin
            begin
               Prompt := To_Unbounded_String (Get (Reply));
            exception
               when others =>
                  Let_Go (Reply);
                  raise;
            end;
            Let_Go (Reply);
            Run_Prompt (Item.Bus, To_String (Prompt));
         end;
      end loop;
      Finish (Item);
      return (if Count = 0 then Not_Found else Done);
   exception
      when Stop =>
         Finish (Item);
         return Stopped_With;
   end Forget;

end Hostkit.Secrets;
