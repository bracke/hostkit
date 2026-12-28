with Ada.Characters.Handling;
with Ada.Numerics.Long_Elementary_Functions;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;

package body Hostkit.Speech.Voices is

   use Ada.Strings.Unbounded;

   function Mac_Voice (Listing : String; Language : String) return String is
      use Ada.Characters.Handling;
      --  Language as a locale: "en-GB" as "en_gb", and its language alone.
      Wanted : String := To_Lower (Language);
      Dash : constant Natural := Ada.Strings.Fixed.Index (Language, "-");
      Primary : constant String :=
        To_Lower (if Dash = 0 then Language else Language (Language'First .. Dash - 1));
      Same_Region, Same_Language : Unbounded_String;
      Line_First : Natural := Listing'First;
   begin
      if Language'Length = 0 then
         return "";
      end if;
      for C of Wanted loop
         if C = '-' then
            C := '_';
         end if;
      end loop;
      while Line_First <= Listing'Last loop
         declare
            Line_Last : Natural := Ada.Strings.Fixed.Index (Listing (Line_First .. Listing'Last), [ASCII.LF]);
         begin
            Line_Last := (if Line_Last = 0 then Listing'Last else Line_Last - 1);
            declare
               Line : constant String := Listing (Line_First .. Line_Last);
               Hash : constant Natural := Ada.Strings.Fixed.Index (Line, "#");
               Head : constant String :=
                 Ada.Strings.Fixed.Trim ((if Hash = 0 then Line else Line (Line'First .. Hash - 1)),
                                         Ada.Strings.Both);
               Gap : constant Natural := Ada.Strings.Fixed.Index (Head, " ", Ada.Strings.Backward);
            begin
               if Hash > 0 and then Gap > 0 then
                  declare
                     Locale : constant String := To_Lower (Head (Gap + 1 .. Head'Last));
                     Name : constant String := Ada.Strings.Fixed.Trim (Head (Head'First .. Gap - 1), Ada.Strings.Both);
                     Under : constant Natural := Ada.Strings.Fixed.Index (Locale, "_");
                     Its_Language : constant String :=
                       (if Under = 0 then Locale else Locale (Locale'First .. Under - 1));
                  begin
                     --  Head is trimmed, so a name stands before its last space.
                     if Locale = Wanted then
                        if Length (Same_Region) = 0 then
                           Same_Region := To_Unbounded_String (Name);
                        end if;
                     elsif Its_Language = Primary and then Length (Same_Language) = 0 then
                        Same_Language := To_Unbounded_String (Name);
                     end if;
                  end;
               end if;
            end;
            Line_First := Line_Last + 2;
         end;
      end loop;
      return To_String (if Length (Same_Region) > 0 then Same_Region else Same_Language);
   end Mac_Voice;

   function Sapi_Steps (Rate : Speech_Rate) return Integer is
     (Integer (Long_Float'Rounding
        (10.0 * Ada.Numerics.Long_Elementary_Functions.Log (Long_Float (Rate) / 100.0)
         / Ada.Numerics.Long_Elementary_Functions.Log (3.0))));

   function Dispatcher_Rate (Rate : Speech_Rate) return Integer is
     (if Rate >= 100 then Rate - 100 else 2 * (Rate - 100));

   function Say_Rate (Rate : Speech_Rate) return Positive is (175 * Rate / 100);

   function Sapi_Markup (Text : String; Language_Id : Natural; Rate : Speech_Rate := 100) return String is
      Steps : constant Integer := Sapi_Steps (Rate);
      function Paced (Inner : String) return String is
        (if Steps = 0 then Inner
         else "<rate absspeed=""" & Ada.Strings.Fixed.Trim (Steps'Image, Ada.Strings.Left) & """>" & Inner
              & "</rate>");
      Digits_Of : constant String := "0123456789abcdef";
      function Hex (Value : Natural) return String is
        (if Value < 16 then [Digits_Of (Value + 1)] else Hex (Value / 16) & Digits_Of (Value mod 16 + 1));
      Escaped : Unbounded_String;
   begin
      for C of Text loop
         case C is
            when '<' => Append (Escaped, "&lt;");
            when '>' => Append (Escaped, "&gt;");
            when '&' => Append (Escaped, "&amp;");
            when others => Append (Escaped, C);
         end case;
      end loop;
      if Language_Id = 0 then
         return Paced (To_String (Escaped));
      end if;
      return Paced ("<voice required=""Language=" & Hex (Language_Id) & """>" & To_String (Escaped) & "</voice>");
   end Sapi_Markup;

end Hostkit.Speech.Voices;
