with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;

package body Hostkit.User_Folders is

   --  The words between a line's quotes, a backslash taken off what it
   --  escapes; "" for a line with no quoted value.
   function Quoted (Value : String) return String is
      Result : String (1 .. Value'Length);
      Last   : Natural := 0;
      Index  : Integer := Value'First;
   begin
      if Value = "" or else Value (Value'First) /= '"' then
         return "";
      end if;
      Index := Index + 1;
      while Index <= Value'Last loop
         if Value (Index) = '"' then
            return Result (1 .. Last);
         elsif Value (Index) = '\' and then Index < Value'Last then
            Index := Index + 1;
         end if;
         Last := Last + 1;
         Result (Last) := Value (Index);
         Index := Index + 1;
      end loop;
      return "";
   end Quoted;

   function Folder_In (Text, Name, Home : String) return String is
      use Ada.Strings.Unbounded;
      Home_Word : constant String := "$HOME";
      Found     : Unbounded_String;
      First     : Integer := Text'First;

      procedure Take (Line : String) is
         Equals : constant Natural := Ada.Strings.Fixed.Index (Line, "=");
      begin
         if Equals > 0 and then Line (Line'First .. Equals - 1) = Name then
            Found := To_Unbounded_String
              (Quoted (Ada.Strings.Fixed.Trim (Line (Equals + 1 .. Line'Last), Ada.Strings.Both)));
         end if;
      end Take;

      function Without_Slash (Path : String) return String is
        (if Path'Length > 1 and then Path (Path'Last) = '/'
         then Path (Path'First .. Path'Last - 1) else Path);
   begin
      for Index in Text'Range loop
         if Text (Index) = ASCII.LF then
            Take (Ada.Strings.Fixed.Trim (Text (First .. Index - 1), Ada.Strings.Both));
            First := Index + 1;
         end if;
      end loop;
      Take (Ada.Strings.Fixed.Trim (Text (First .. Text'Last), Ada.Strings.Both));

      declare
         Value : constant String := To_String (Found);
         In_Home : constant Boolean :=
           Value'Length >= Home_Word'Length
           and then Value (Value'First .. Value'First + Home_Word'Length - 1) = Home_Word
           and then (Value'Length = Home_Word'Length or else Value (Value'First + Home_Word'Length) = '/');
         Path : constant String :=
           Without_Slash
             (if In_Home then Home & Value (Value'First + Home_Word'Length .. Value'Last) else Value);
      begin
         return (if Path = "" or else Path (Path'First) /= '/' or else Path = Home then "" else Path);
      end;
   end Folder_In;

end Hostkit.User_Folders;
