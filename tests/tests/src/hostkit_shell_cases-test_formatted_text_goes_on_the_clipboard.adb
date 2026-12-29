separate (Hostkit_Shell_Cases)
procedure Test_Formatted_Text_Goes_On_The_Clipboard
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   Fragment : constant String := "<p><b>Bold</b> " & Character'Val (16#C3#) & Character'Val (16#A9#) & "</p>";
   Document : constant String := Hostkit.Rich_Clipboard.Windows_Document (Fragment);
   --  The ten digits after Name in the header, as a number.
   function Offset (Name : String) return Natural is
      At_Name : constant Natural := Ada.Strings.Fixed.Index (Document, Name & ":");
   begin
      return Natural'Value (Document (At_Name + Name'Length + 1 .. At_Name + Name'Length + 10));
   end Offset;
   Start_HTML : constant Natural := Offset ("StartHTML");
   Start_Fragment : constant Natural := Offset ("StartFragment");
   End_Fragment : constant Natural := Offset ("EndFragment");
begin
   --  Offsets count bytes from the document's start, from 0.
   Assert (Document (Document'First .. Document'First + 10) = "Version:0.9", "the header first");
   Assert (Document (Document'First + Start_HTML .. Document'First + Start_HTML + 11) = "<html><body>",
           "StartHTML at the document");
   Assert (Document (Document'First + Start_Fragment .. Document'First + End_Fragment - 1) = Fragment,
           "the fragment between its offsets, its bytes counted, not its characters");
   Assert (Offset ("EndHTML") = Document'Length, "EndHTML at the end");
   Assert (not Hostkit.Rich_Clipboard.Put ([1 .. Hostkit.Rich_Clipboard.Most_Bytes => 'a'], "a"),
           "more than Most_Bytes was put on the clipboard");
   case Hostkit.Host.Current is
      when Hostkit.Host.Windows =>
         Assert (Hostkit.Rich_Clipboard.Put (Fragment, "Bold " & Character'Val (16#C3#) & Character'Val (16#A9#)),
                 "Windows refused HTML on its clipboard");
      when Hostkit.Host.Linux =>
         Assert (not Hostkit.Rich_Clipboard.Put (Fragment, "Bold"), "Linux took HTML alone");
      when others =>
         null;
   end case;
end Test_Formatted_Text_Goes_On_The_Clipboard;
