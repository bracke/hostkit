separate (Hostkit_Shell_Cases)
procedure Test_A_File_Held_Open_For_Reading_Can_Be_Replaced
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   Path : constant String :=
     Ada.Directories.Compose (Ada.Directories.Current_Directory, "hostkit-held-replace.tmp");
   Temporary : constant String := Path & ".new";
   Held : D.Descriptor;
   Fresh : D.Descriptor;
   Old_Bytes : constant Ada.Streams.Stream_Element_Array (1 .. 3) := [111, 108, 100];
   New_Bytes : constant Ada.Streams.Stream_Element_Array (1 .. 3) := [110, 101, 119];
   Buffer : Ada.Streams.Stream_Element_Array (1 .. 8);
   Last : Ada.Streams.Stream_Element_Offset;
   type Modes is array (Positive range <>) of D.Open_Mode;
   Held_Modes : constant Modes := [D.Open_Read, D.Open_Read_For_Following];

   procedure Put (Name : String; Bytes : Ada.Streams.Stream_Element_Array) is
      Item : D.Descriptor;
   begin
      Assert (D.Open_File (Name, D.Open_Write_Truncate, Item), "could not write " & Name);
      Assert (D.Write (Item, Bytes, Last) = D.Transfer_Ok, "writing " & Name & " failed");
      D.Close (Item);
   end Put;
begin
   Put (Path, Old_Bytes);
   --  A reader holds the file, as a document viewer holds the document it shows, while an atomic
   --  write renames the finished file over it. Windows refuses that rename unless the reader's
   --  handle shares delete.
   for Mode of Held_Modes loop
      Put (Temporary, New_Bytes);
      Assert (D.Open_File (Path, Mode, Held), "could not open the file to hold " & Mode'Image);
      Assert (Hostkit.Fs.Replace_File (Temporary, Path),
              "a file held open with " & Mode'Image & " could not be replaced");
      Assert (D.Read (Held, Buffer, Last) = D.Transfer_Ok and then Last = 3 and then Buffer (1 .. 3) = Old_Bytes,
              "the holder no longer read the bytes it opened");
      D.Close (Held);
      Assert (D.Open_File (Path, D.Open_Read, Fresh), "could not open the replaced file");
      Assert (D.Read (Fresh, Buffer, Last) = D.Transfer_Ok and then Last = 3 and then Buffer (1 .. 3) = New_Bytes,
              "the path did not name the replacement");
      D.Close (Fresh);
      Put (Path, Old_Bytes);
   end loop;
   Ada.Directories.Delete_File (Path);
end Test_A_File_Held_Open_For_Reading_Can_Be_Replaced;
