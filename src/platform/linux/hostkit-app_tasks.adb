with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Streams.Stream_IO;

with Hostkit.Desktop_Entries;
with Hostkit.Fs;

--  The places go into a copy of the shipped desktop entry in the user's
--  applications folder (the package's description): the shipped entry's
--  [Desktop Entry] group as it is, its Actions with one more for each
--  place, its own action groups, then one group a place, each starting the
--  program on the place. The tasks are the shipped entry's own actions.
package body Hostkit.App_Tasks is

   use Ada.Strings.Unbounded;
   use type Ada.Directories.File_Kind;
   use type Ada.Directories.File_Size;

   LF : constant Character := ASCII.LF;

   Marker : constant String := "X-Hostkit-Generated=true";

   --  What KDE lists between two actions to have a line drawn there. Another
   --  desktop would take it for an action without a name.
   Separator : constant String := "_SEPARATOR_;";

   --  Whether the desktop is KDE's: XDG_CURRENT_DESKTOP holds its names,
   --  apart by ":".
   function Is_Kde return Boolean is
      Name : constant String := "XDG_CURRENT_DESKTOP";
   begin
      return Ada.Environment_Variables.Exists (Name)
        and then Index (To_Unbounded_String (":" & Ada.Environment_Variables.Value (Name) & ":"), ":KDE:") > 0;
   end Is_Kde;

   --  The places a file may hold: far more than an icon's menu shows.
   Max_File_Bytes : constant := 1024 * 1024;

   function Trimmed (Value : Natural) return String is
      Image : constant String := Natural'Image (Value);
   begin
      return Image (Image'First + 1 .. Image'Last);
   end Trimmed;

   function Starts (Line, Prefix : String) return Boolean is
     (Line'Length >= Prefix'Length and then Line (Line'First .. Line'First + Prefix'Length - 1) = Prefix);

   --  A file's text, or "" when it cannot be read or is too large.
   function Text_Of (Path : String) return String is
      use Ada.Streams.Stream_IO;
      File : File_Type;
   begin
      if not Ada.Directories.Exists (Path)
        or else Ada.Directories.Kind (Path) /= Ada.Directories.Ordinary_File
        or else Ada.Directories.Size (Path) > Max_File_Bytes
      then
         return "";
      end if;
      Open (File, In_File, Path);
      declare
         Text : String (1 .. Natural (Size (File)));
      begin
         String'Read (Stream (File), Text);
         Close (File);
         return Text;
      end;
   exception
      when others =>
         --  Unreadable: as no file.
         if Is_Open (File) then
            Close (File);
         end if;
         return "";
   end Text_Of;

   --  A desktop entry's string value for Text: line ends and backslashes
   --  escaped, other control characters left out.
   function Value_Text (Text : String) return String is
      Result : Unbounded_String;
   begin
      for Char of Text loop
         case Char is
            when '\' => Append (Result, "\\");
            when ASCII.LF => Append (Result, "\n");
            when ASCII.HT => Append (Result, "\t");
            when ASCII.CR => Append (Result, "\r");
            when ASCII.NUL .. ASCII.BS | ASCII.VT .. ASCII.FF | ASCII.SO .. ASCII.US | ASCII.DEL => null;
            when others => Append (Result, Char);
         end case;
      end loop;
      return To_String (Result);
   end Value_Text;

   --  An Exec argument for Text: quoted, the specification's four reserved
   --  characters escaped, a percent sign doubled (it starts a field code).
   function Exec_Argument (Text : String) return String is
      Result : Unbounded_String := To_Unbounded_String ("""");
   begin
      for Char of Text loop
         case Char is
            when '"' | '`' | '$' | '\' => Append (Result, '\' & Char);
            when '%' => Append (Result, "%%");
            when others => Append (Result, Char);
         end case;
      end loop;
      Append (Result, '"');
      return To_String (Result);
   end Exec_Argument;

   --  The copy for Shipped's text, with Recent and Other added; "" when
   --  Shipped is no entry to copy.
   function Copy_Of (Shipped : String; Recent, Other : Task_Vectors.Vector) return String is
      Lines     : constant Boolean := Is_Kde;
      Count     : Natural := 0;
      Main      : Unbounded_String;
      Groups    : Unbounded_String;
      Actions   : Unbounded_String;
      Program   : Unbounded_String;
      Has_Try   : Boolean := False;
      In_Main   : Boolean := False;
      Seen_Main : Boolean := False;
      First     : Positive := Shipped'First;

      --  Items' actions and their groups, numbered on from those before.
      procedure Add (Items : Task_Vectors.Vector) is
      begin
         if Lines and then Length (Actions) > 0 and then not Items.Is_Empty then
            Append (Actions, Separator);
         end if;
         for Item of Items loop
            declare
               Command : Unbounded_String := To_Unbounded_String (Exec_Argument (To_String (Program)));
            begin
               Count := Count + 1;
               Append (Actions, "recent-" & Trimmed (Count) & ";");
               for Argument of Item.Arguments loop
                  Append (Command, " " & Exec_Argument (To_String (Argument)));
               end loop;
               Append (Groups, LF & "[Desktop Action recent-" & Trimmed (Count) & "]" & LF);
               Append (Groups, "Name=" & Value_Text (To_String (Item.Title)) & LF);
               if Length (Item.Icon) > 0 then
                  Append (Groups, "Icon=" & Value_Text (To_String (Item.Icon)) & LF);
               end if;
               Append (Groups, "Exec=" & Value_Text (To_String (Command)) & LF);
            end;
         end loop;
      end Add;
   begin
      while First <= Shipped'Last loop
         declare
            Last : Natural := First;
         begin
            while Last <= Shipped'Last and then Shipped (Last) /= LF loop
               Last := Last + 1;
            end loop;
            declare
               Line : constant String := Shipped (First .. Last - 1);
            begin
               if Starts (Line, "[") then
                  In_Main := Line = "[Desktop Entry]";
                  Seen_Main := Seen_Main or else In_Main;
               end if;
               if not In_Main then
                  if Seen_Main then
                     Append (Groups, Line & LF);
                  end if;
               elsif Starts (Line, "Actions=") then
                  Actions := To_Unbounded_String (Line (Line'First + 8 .. Line'Last));
               elsif Line = Marker then
                  null;
               else
                  if Starts (Line, "TryExec=") then
                     Has_Try := True;
                  elsif Starts (Line, "Exec=") then
                     declare
                        Decoded   : Unbounded_String;
                        Arguments : String_Vectors.Vector;
                     begin
                        if Hostkit.Desktop_Entries.Decode_Value (Line (Line'First + 5 .. Line'Last), Decoded)
                          and then Hostkit.Desktop_Entries.Split_Exec (To_String (Decoded), Arguments)
                          and then not Arguments.Is_Empty
                        then
                           Program := Arguments.First_Element;
                        end if;
                     end;
                  end if;
                  Append (Main, Line & LF);
               end if;
            end;
            First := Last + 1;
         end;
      end loop;
      if not Seen_Main or else Length (Program) = 0 then
         return "";
      end if;
      if Length (Actions) > 0 and then Element (Actions, Length (Actions)) /= ';' then
         Append (Actions, ';');
      end if;
      Add (Recent);
      Add (Other);
      if not Has_Try then
         --  Once the program is gone the desktop passes the copy over.
         Append (Main, "TryExec=" & Value_Text (To_String (Program)) & LF);
      end if;
      Append (Main, Marker & LF);
      if Length (Actions) > 0 then
         Append (Main, "Actions=" & To_String (Actions) & LF);
      end if;
      return To_String (Main) & To_String (Groups);
   end Copy_Of;

   procedure Set
     (Tasks        : Task_Vectors.Vector;
      Recent_Title : String := "";
      Recent       : Task_Vectors.Vector := Task_Vectors.Empty_Vector;
      Desktop_Id   : String := "")
   is
      Outcome : Publication;
   begin
      Publish (Outcome, Tasks, Recent_Title, Recent, "", Task_Vectors.Empty_Vector, Desktop_Id);
   end Set;

   procedure Publish
     (Result       : out Publication;
      Tasks        : Task_Vectors.Vector;
      Recent_Title : String;
      Recent       : Task_Vectors.Vector;
      Other_Title  : String;
      Other        : Task_Vectors.Vector;
      Desktop_Id   : String)
   is
      pragma Unreferenced (Tasks, Recent_Title, Other_Title);
      Folders : constant String_Vectors.Vector := Hostkit.Desktop_Entries.Application_Folders;
      Shipped : Unbounded_String;
   begin
      Result := Refused;
      if Desktop_Id = "" or else Folders.Is_Empty then
         Result := Not_Installed;
         return;
      end if;
      for Index in Folders.First_Index + 1 .. Folders.Last_Index loop
         declare
            Path : constant String := Hostkit.Fs.Join (To_String (Folders (Index)), Desktop_Id);
         begin
            if Ada.Directories.Exists (Path) then
               Shipped := To_Unbounded_String (Text_Of (Path));
               exit when Length (Shipped) > 0;
            end if;
         end;
      end loop;
      if Length (Shipped) = 0 then
         --  An old generated copy may still expose history after uninstall.
         declare
            Name : constant String := Hostkit.Fs.Join (To_String (Folders.First_Element), Desktop_Id);
         begin
            if Ada.Directories.Exists (Name) and then
              Ada.Strings.Unbounded.Index (To_Unbounded_String (Text_Of (Name)), LF & Marker & LF) /= 0
            then
               if Recent.Is_Empty and then Other.Is_Empty and then Hostkit.Fs.Delete_File (Name) then
                  Result := Published;
               end if;
            else
               Result := Not_Installed;
            end if;
         end;
         return;
      end if;
      declare
         Folder  : constant String := To_String (Folders.First_Element);
         Target  : constant String := Hostkit.Fs.Join (Folder, Desktop_Id);
         Present : constant String := Text_Of (Target);
         Copy    : constant String := Copy_Of (To_String (Shipped), Recent, Other);
      begin
         if Copy = "" then
            return;
         elsif Copy = Present then
            Result := Published;
            return;
         elsif Ada.Directories.Exists (Target)
           and then Ada.Strings.Unbounded.Index (To_Unbounded_String (Present), LF & Marker & LF) = 0
         then
            --  The user's own entry: theirs to keep.
            return;
         end if;
         Ada.Directories.Create_Path (Folder);
         declare
            use Ada.Streams.Stream_IO;
            Temporary : constant String := Target & ".hostkit-new";
            File      : File_Type;
         begin
            Create (File, Out_File, Temporary);
            String'Write (Stream (File), Copy);
            Close (File);
            if not Hostkit.Fs.Replace_File (Temporary, Target) then
               Ada.Directories.Delete_File (Temporary);
            else
               Result := Published;
            end if;
         end;
      end;
   exception
      when others =>
         --  A folder that cannot be written: the menu keeps what it had.
         Result := Refused;
   end Publish;

   procedure Take_Chosen (Found : out Boolean; Chosen : out App_Task) is
   begin
      Found := False;
      Chosen := (others => <>);
   end Take_Chosen;

end Hostkit.App_Tasks;
