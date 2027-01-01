with Ada.Strings.Unbounded;
with Hostkit.Spawn;

--  osascript sets the clipboard to a record of the HTML and the plain text, each given as
--  hexadecimal data, so no text needs quoting for AppleScript.
package body Hostkit.Rich_Clipboard is

   use Ada.Strings.Unbounded;
   use type Hostkit.Spawn.Spawn_Outcome;
   use type Hostkit.Spawn.Wait_State;

   function Windows_Document (Fragment : String) return String is separate;

   function Hex (Value : String) return String is
      Digit : constant String := "0123456789ABCDEF";
      Result : String (1 .. 2 * Value'Length);
   begin
      for I in Value'Range loop
         Result (2 * (I - Value'First) + 1) := Digit (Character'Pos (Value (I)) / 16 + 1);
         Result (2 * (I - Value'First) + 2) := Digit (Character'Pos (Value (I)) mod 16 + 1);
      end loop;
      return Result;
   end Hex;

   function Put (Fragment, Plain : String) return Boolean is
      --  AppleScript's chevrons, in UTF-8.
      Open : constant String := Character'Val (16#C2#) & Character'Val (16#AB#);
      Close : constant String := Character'Val (16#C2#) & Character'Val (16#BB#);
      Arguments : String_Vectors.Vector;
      Item : Hostkit.Spawn.Process_Handle;
      Result : Hostkit.Spawn.Status;
   begin
      if Fragment'Length + Plain'Length > Most_Bytes then
         return False;
      end if;
      Arguments.Append (To_Unbounded_String ("-e"));
      Arguments.Append (To_Unbounded_String
        ("set the clipboard to {" & Open & "class HTML" & Close & ":" & Open & "data HTML"
         & Hex ("<html><body>" & Fragment & "</body></html>") & Close & ", " & Open & "class utf8" & Close & ":"
         & Open & "data utf8" & Hex (Plain) & Close & "}"));
      if Hostkit.Spawn.Start ("osascript", Arguments, (others => <>), Item) /= Hostkit.Spawn.Spawn_Ok then
         return False;
      end if;
      if not Hostkit.Spawn.Wait (Item, Hostkit.Spawn.Wait_Block, Result) then
         Hostkit.Spawn.Release (Item);
         return False;
      end if;
      Hostkit.Spawn.Release (Item);
      return Result.State = Hostkit.Spawn.Wait_Exited and then Result.Exit_Code = 0;
   end Put;

   procedure Use_Selection (Name : String) is
      pragma Unreferenced (Name);
   begin
      null;
   end Use_Selection;

end Hostkit.Rich_Clipboard;
