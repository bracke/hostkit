package body Hostkit.Held_Entries is

   function Open
     (Path : String;
      Item : out Hostkit.Descriptors.Descriptor;
      Kind : out Entry_Kind) return Boolean
   is
      pragma Unreferenced (Path);
   begin
      Item := Hostkit.Descriptors.From_Native_Value (-1);
      Kind := Other_Entry;
      return False;
   end Open;

   function Open_In
     (Folder : Hostkit.Descriptors.Descriptor;
      Name   : String;
      Item   : out Hostkit.Descriptors.Descriptor;
      Kind   : out Entry_Kind) return Boolean
   is
      pragma Unreferenced (Folder, Name);
   begin
      Item := Hostkit.Descriptors.From_Native_Value (-1);
      Kind := Other_Entry;
      return False;
   end Open_In;

   function Create_In
     (Folder : Hostkit.Descriptors.Descriptor;
      Name   : String;
      Item   : out Hostkit.Descriptors.Descriptor) return Boolean
   is
      pragma Unreferenced (Folder, Name);
   begin
      Item := Hostkit.Descriptors.From_Native_Value (-1);
      return False;
   end Create_In;

   function Move_In
     (Folder : Hostkit.Descriptors.Descriptor;
      From   : String;
      To     : String) return Boolean
   is
      pragma Unreferenced (Folder, From, To);
   begin
      return False;
   end Move_In;

   function Delete_In
     (Folder : Hostkit.Descriptors.Descriptor;
      Name   : String) return Boolean
   is
      pragma Unreferenced (Folder, Name);
   begin
      return False;
   end Delete_In;

end Hostkit.Held_Entries;
