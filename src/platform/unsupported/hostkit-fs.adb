with Ada.IO_Exceptions;
with Ada.Environment_Variables;
with Ada.Strings.Fixed;

with GNAT.OS_Lib;

with Interfaces.C_Streams;

package body Hostkit.Fs is

   --  An unknown host: nothing is claimed, and nothing is pretended.
   function Is_Hidden (Path : String) return Boolean is
      pragma Unreferenced (Path);
   begin
      return False;
   end Is_Hidden;

   function Kind_Of (Path : String) return Entry_Kind is
   begin
      if Path = "" or else not Ada.Directories.Exists (Path) then
         return Missing_Entry;
      end if;
      case Ada.Directories.Kind (Path) is
         when Ada.Directories.Directory =>
            return Directory_Entry;
         when Ada.Directories.Ordinary_File =>
            return Ordinary_File_Entry;
         when Ada.Directories.Special_File =>
            return Special_File_Entry;
      end case;
   exception
      when others =>
         return Missing_Entry;
   end Kind_Of;

   --  GNAT's Exists cannot tell a refusal from nothing, and "cannot tell" is
   --  not "nothing there": only an empty path is known absent; an entry
   --  Exists sees is there; anything else the host will not say.
   function Entry_Is_Absent (Path : String) return Boolean is
   begin
      if Path = "" then
         return True;
      elsif Ada.Directories.Exists (Path) then
         return False;
      end if;
      raise Ada.Directories.Use_Error with Path & ": this host cannot tell nothing from a refusal";
   end Entry_Is_Absent;

   --  GNAT's own, with its limits; no link is known here (Is_Link), so
   --  Follow_Links changes nothing.
   function Size_Of (Path : String; Follow_Links : Boolean := True) return Ada.Directories.File_Size is
      pragma Unreferenced (Follow_Links);
   begin
      return Ada.Directories.Size (Path);
   end Size_Of;

   function Modification_Time_Of (Path : String; Follow_Links : Boolean := True) return Ada.Calendar.Time is
      pragma Unreferenced (Follow_Links);
   begin
      return Ada.Directories.Modification_Time (Path);
   end Modification_Time_Of;

   function Is_Owner_Readable (Path : String) return Boolean is
   begin
      return GNAT.OS_Lib.Is_Owner_Readable_File (Path);
   exception
      when others =>
         return False;
   end Is_Owner_Readable;

   function Is_Owner_Writable (Path : String) return Boolean is
   begin
      return GNAT.OS_Lib.Is_Owner_Writable_File (Path);
   exception
      when others =>
         return False;
   end Is_Owner_Writable;

   function Is_Link (Path : String) return Boolean is
      pragma Unreferenced (Path);
   begin
      return False;
   end Is_Link;

   function Create_Link
     (Target    : String;
      Link_Path : String)
      return Boolean
   is
      pragma Unreferenced (Target, Link_Path);
   begin
      return False;
   end Create_Link;

   function Is_Executable (Path : String) return Boolean is
      pragma Unreferenced (Path);
   begin
      return False;
   end Is_Executable;

   --  No mode bits on Windows; access is by ACL, and reading it is not done here. Answer
   --  False -- decline to guess rather than reject a key the profile ACL already protects.
   function Accessible_By_Others (Path : String) return Boolean is
      pragma Unreferenced (Path);
   begin
      return False;
   end Accessible_By_Others;

   --  No mode bits here; see the comment on the file-level answer.
   function Directory_Accessible_By_Others (Path : String) return Boolean is
      pragma Unreferenced (Path);
   begin
      return False;
   end Directory_Accessible_By_Others;

   --  No mode bits to set, and this does not write an ACL; see the spec.

   --  None of these exist on this host; see the spec for what each would mean.
   function Set_Owner (Path : String; User : Integer; Group : Integer) return Boolean is
      pragma Unreferenced (Path, User, Group);
   begin
      return False;
   end Set_Owner;

   function Set_Extended_Attribute
     (Path  : String;
      Name  : String;
      Value : Ada.Streams.Stream_Element_Array) return Boolean
   is
      pragma Unreferenced (Path, Name, Value);
   begin
      return False;
   end Set_Extended_Attribute;

   function Create_FIFO (Path : String; Mode : Natural) return Boolean is
      pragma Unreferenced (Path, Mode);
   begin
      return False;
   end Create_FIFO;

   function Create_Socket (Path : String; Mode : Natural) return Boolean is
      pragma Unreferenced (Path, Mode);
   begin
      return False;
   end Create_Socket;

   function Special_File_Info_Of (Path : String) return Special_File_Info is
      pragma Unreferenced (Path);
   begin
      return (Available => False, Kind => Not_Special, Device => 0, Mode => 0);
   end Special_File_Info_Of;

   function Create_Device
     (Path   : String;
      Kind   : Device_Kind;
      Device : Interfaces.Unsigned_64;
      Mode   : Natural) return Boolean
   is
      pragma Unreferenced (Path, Kind, Device, Mode);
   begin
      return False;
   end Create_Device;

   function Create_Hard_Link (Target : String; Link_Path : String) return Boolean is
      pragma Unreferenced (Target, Link_Path);
   begin
      return False;
   end Create_Hard_Link;

   function Make_Private (Path : String) return Boolean is
      pragma Unreferenced (Path);
   begin
      return False;
   end Make_Private;

   function Replace_File
     (Source : String;
      Target : String)
      return Boolean
   is
      pragma Unreferenced (Source, Target);
   begin
      return False;
   end Replace_File;

   --  The host refuses an existing target in the same atomic move.
   function Move_No_Replace
     (Source : String;
      Target : String)
      return Boolean
   is
      pragma Unreferenced (Source, Target);
   begin
      return False;
   end Move_No_Replace;

   function Move_Without_Native_No_Replace (Source : String; Target : String) return Move_Outcome is
      pragma Unreferenced (Source, Target);
   begin
      return Move_Unsupported;
   end Move_Without_Native_No_Replace;

   --  No native exclusive rename on this host.
   function Move_Exclusive (Source, Target : String) return Boolean is
      pragma Unreferenced (Source, Target);
   begin
      return False;
   end Move_Exclusive;

   function Move_No_Replace_Outcome
     (Source : String;
      Target : String)
      return Move_Outcome
   is
      pragma Unreferenced (Source, Target);
   begin
      return Move_Unsupported;
   end Move_No_Replace_Outcome;

   function Read_Link_Target
     (Path   : String;
      Target : out Ada.Strings.Unbounded.Unbounded_String)
      return Boolean
   is
      pragma Unreferenced (Path);
   begin
      Target := Ada.Strings.Unbounded.Null_Unbounded_String;
      return False;
   end Read_Link_Target;

   function Delete_Link (Path : String) return Boolean is
      pragma Unreferenced (Path);
   begin
      return False;
   end Delete_Link;

   function Delete_Tree_No_Follow (Path : String) return Delete_Tree_Outcome is
      pragma Unreferenced (Path);
   begin
      return Tree_Delete_Unsupported;
   end Delete_Tree_No_Follow;

   procedure Read_Beneath
     (Root    : String;
      Path    : String;
      Most    : Natural;
      Text    : out Ada.Strings.Unbounded.Unbounded_String;
      Outcome : out Read_Beneath_Outcome)
   is
      pragma Unreferenced (Root, Path, Most);
   begin
      Text := Ada.Strings.Unbounded.Null_Unbounded_String;
      Outcome := Read_Unsupported;
   end Read_Beneath;

   function Real_Path (Path : String) return String is
      pragma Unreferenced (Path);
   begin
      return "";
   end Real_Path;

   function Canonical_Path (Path : String) return String is
      pragma Unreferenced (Path);
   begin
      return "";
   end Canonical_Path;

   --  No body for this host: say so by saying nothing, rather than guessing at
   --  a layout that may not exist.
   function Own_Executable return String is
   begin
      return "";
   end Own_Executable;

   function Own_Program return String is (Own_Executable);

   function Own_Executable_Directory return String is
   begin
      return "";
   end Own_Executable_Directory;

   function Home_Directory return String is
   begin
      if Ada.Environment_Variables.Exists ("HOME") then
         return Ada.Environment_Variables.Value ("HOME");
      end if;
      return "";
   end Home_Directory;

   --  No answer here. A Windows profile folder belongs to whoever is logged
   --  in, and there is no supported way to ask where another account's lives
   --  without that account's credentials -- so this refuses rather than
   --  guessing at C:\\Users\\<name>, which is a convention rather than a rule
   --  and is wrong on a domain-joined machine.
   function Home_Directory_Of (User : String) return String is
      pragma Unreferenced (User);
   begin
      return "";
   end Home_Directory_Of;

   function User_Places return User_Place_List is ([]);

   function Application_Data_Directories return Path_List is ([]);

   function Font_Directories return Path_List is ([]);

   function Application_Data_Directory return String is
   begin
      return "";
   end Application_Data_Directory;

   function Cache_Directory return String is
   begin
      return "";
   end Cache_Directory;

   function Config_Directory return String is
   begin
      return "";
   end Config_Directory;

   function Templates_Directory return String is
   begin
      return "";
   end Templates_Directory;

   function Downloads_Directory return String is
   begin
      return "";
   end Downloads_Directory;

   function Log_Directory return String is
   begin
      return "";
   end Log_Directory;

   function Temp_Directory return String is
   begin
      if Ada.Environment_Variables.Exists ("TMPDIR")
        and then Ada.Environment_Variables.Value ("TMPDIR") /= ""
      then
         return Ada.Environment_Variables.Value ("TMPDIR");
      end if;
      return "/tmp";
   end Temp_Directory;

   function Create_Temporary_Directory (Prefix : String) return String is
      Base : constant String := Temp_Directory;

      function Image (Value : Natural) return String is
        (Ada.Strings.Fixed.Trim (Natural'Image (Value), Ada.Strings.Left));

      function Time_Image return String is
         Raw : constant String := Duration'Image (Ada.Calendar.Seconds (Ada.Calendar.Clock));
         Result : String := Raw;
      begin
         for C of Result loop
            if C = ' ' or else C = '.' then
               C := '-';
            end if;
         end loop;
         return Result;
      end Time_Image;

      function Safe_Prefix return String is
         Result : String := Prefix;
      begin
         for C of Result loop
            if not (C in 'A' .. 'Z' or else C in 'a' .. 'z'
                    or else C in '0' .. '9' or else C = '-' or else C = '_')
            then
               C := '-';
            end if;
         end loop;
         return (if Result = "" then "hostkit-temp" else Result);
      end Safe_Prefix;
   begin
      for Attempt in 1 .. 1000 loop
         declare
            Candidate : constant String :=
              Ada.Directories.Compose
                (Containing_Directory => Base,
                 Name => Safe_Prefix & "-" & Time_Image & "-" & Image (Attempt));
         begin
            Ada.Directories.Create_Directory (Candidate);
            return Candidate;
         exception
            when Ada.Directories.Name_Error | Ada.Directories.Use_Error =>
               null;
         end;
      end loop;
      return "";
   end Create_Temporary_Directory;

   function Uses_Dos_Filename_Rules (Path : String) return Boolean is
      pragma Unreferenced (Path);
   begin
      --  A host Hostkit has no body for: decline to guess a restriction.
      return False;
   end Uses_Dos_Filename_Rules;

   function Folds_Name_Case (Directory : String) return Boolean is
      pragma Unreferenced (Directory);
   begin
      return False;
   end Folds_Name_Case;

   function Leaf_Name_Limit_At (Directory : String) return Leaf_Name_Limit is
      pragma Unreferenced (Directory);
   begin
      --  A host Hostkit has no body for: the POSIX limit.
      return (Unit => Bytes, Most => 255);
   end Leaf_Name_Limit_At;

   function Stored_Spelling (Path : String) return String is (Path);

   ---------------
   -- Separator --
   ---------------

   --  A host this build does not know is assumed to write the separator
   --  that most of them do.
   function Separator return Character is ('/');

   ---------------------------
   -- Search_Path_Delimiter --
   ---------------------------

   function Search_Path_Delimiter return Character is
   begin
      return ':';
   end Search_Path_Delimiter;

   ------------------------
   -- Executable_Suffix --
   ------------------------

   function Executable_Suffix return String is
   begin
      return "";
   end Executable_Suffix;

   -----------------------
   -- Starts_When_Named --
   -----------------------

   --  The same question as Is_Executable here: a file the kernel will start is
   --  one with the bit set, and what it does with a `#!` line is its own
   --  business rather than the caller's.
   function Starts_When_Named (Path : String) return Boolean
   is (Is_Executable (Path));

   ------------------
   -- Null_Device --
   ------------------

   -------------------
   -- Creation_Mask --
   -------------------

   function Creation_Mask (Value : out Natural) return Boolean is
   begin
      Value := 0;
      return False;
   end Creation_Mask;

   function Set_Creation_Mask
     (Value : Natural; Previous : out Natural) return Boolean
   is
      pragma Unreferenced (Value);
   begin
      Previous := 0;
      return False;
   end Set_Creation_Mask;

   function Null_Device return String is
   begin
      --  A host this crate knows nothing about is not promised to have one,
      --  and a plausible guess would be a caller opening something else.
      return "";
   end Null_Device;

   function Delete_Empty_Directory (Path : String) return Boolean is
   begin
      Ada.Directories.Delete_Directory (Path);
      return True;
   exception
      when others =>
         return False;
   end Delete_Empty_Directory;

   --  No host call to make: GNAT's own, with its path limit.
   function Create_Directory (Path : String) return Boolean is
   begin
      if Path = "" or else Kind_Of (Path) /= Missing_Entry then
         return False;
      end if;
      Ada.Directories.Create_Directory (Path);
      return True;
   exception
      when others =>
         return False;
   end Create_Directory;

   function Create_Path (Path : String) return Boolean is separate;

   --  GNAT's own, which removes an ordinary or special file and refuses a
   --  directory.
   function Delete_File (Path : String) return Boolean is
   begin
      if Kind_Of (Path) not in Ordinary_File_Entry | Special_File_Entry then
         return False;
      end if;
      Ada.Directories.Delete_File (Path);
      return True;
   exception
      when others =>
         return False;
   end Delete_File;

   function Current_Directory return String is
   begin
      return Ada.Directories.Current_Directory;
   exception
      when others =>
         return "";
   end Current_Directory;

   --  GNAT's own fopen, with its path limit: nothing here knows better.
   function C_Stream_For (Path : String; Mode : String; Text : Boolean) return Interfaces.C_Streams.FILEs is
      pragma Unreferenced (Text);
      use type Interfaces.C_Streams.FILEs;
      C_Path : aliased constant String := Path & ASCII.NUL;
      C_Mode : aliased constant String := Mode & ASCII.NUL;
      Stream : Interfaces.C_Streams.FILEs := Interfaces.C_Streams.NULL_Stream;
      Error  : Integer := 2;
   begin
      if Path /= "" and then (for all C of Path => C /= ASCII.NUL) then
         Stream := Interfaces.C_Streams.fopen (C_Path'Address, C_Mode'Address);
         Error := GNAT.OS_Lib.Errno;
      end if;
      if Stream /= Interfaces.C_Streams.NULL_Stream then
         return Stream;
      elsif Error = 2 then
         raise Ada.IO_Exceptions.Name_Error with Path & ": " & GNAT.OS_Lib.Errno_Message (Err => Error);
      end if;
      raise Ada.IO_Exceptions.Use_Error with Path & ": " & GNAT.OS_Lib.Errno_Message (Err => Error);
   end C_Stream_For;

   procedure Open_Stream
     (File : in out Ada.Streams.Stream_IO.File_Type;
      Mode : Ada.Streams.Stream_IO.File_Mode;
      Path : String) is separate;

   procedure Create_Stream
     (File : in out Ada.Streams.Stream_IO.File_Type;
      Mode : Ada.Streams.Stream_IO.File_Mode := Ada.Streams.Stream_IO.Out_File;
      Path : String) is separate;

   procedure Open_Text
     (File : in out Ada.Text_IO.File_Type;
      Mode : Ada.Text_IO.File_Mode;
      Path : String) is separate;

   procedure Create_Text
     (File : in out Ada.Text_IO.File_Type;
      Mode : Ada.Text_IO.File_Mode := Ada.Text_IO.Out_File;
      Path : String) is separate;

end Hostkit.Fs;
