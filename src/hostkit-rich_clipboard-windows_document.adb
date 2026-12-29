separate (Hostkit.Rich_Clipboard)
function Windows_Document (Fragment : String) return String is
   Before : constant String := "<html><body>" & ASCII.CR & ASCII.LF & "<!--StartFragment-->";
   After : constant String := "<!--EndFragment-->" & ASCII.CR & ASCII.LF & "</body></html>";
   --  Ten digits each, so the header's own length is fixed.
   function Digits_Of (Value : Natural) return String is
      Image : constant String := Natural'Image (Value);
      Bare : constant String := Image (Image'First + 1 .. Image'Last);
   begin
      return [1 .. 10 - Bare'Length => '0'] & Bare;
   end Digits_Of;
   function Header (Start_HTML, End_HTML, Start_Fragment, End_Fragment : Natural) return String is
     ("Version:0.9" & ASCII.CR & ASCII.LF
      & "StartHTML:" & Digits_Of (Start_HTML) & ASCII.CR & ASCII.LF
      & "EndHTML:" & Digits_Of (End_HTML) & ASCII.CR & ASCII.LF
      & "StartFragment:" & Digits_Of (Start_Fragment) & ASCII.CR & ASCII.LF
      & "EndFragment:" & Digits_Of (End_Fragment) & ASCII.CR & ASCII.LF);
   Size : constant Natural := Header (0, 0, 0, 0)'Length;
   Start_Fragment : constant Natural := Size + Before'Length;
   End_Fragment : constant Natural := Start_Fragment + Fragment'Length;
begin
   return Header (Size, End_Fragment + After'Length, Start_Fragment, End_Fragment) & Before & Fragment & After;
end Windows_Document;
