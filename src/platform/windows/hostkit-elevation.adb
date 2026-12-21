with Ada.Strings.Unbounded;
with Interfaces.C;
with System;
with System.Storage_Elements;

with Hostkit.Windows_Command_Line;
with Hostkit.Windows_Paths;

--  Windows asks with the User Account Control prompt: ShellExecuteW's runas
--  verb starts the program elevated once the user agrees (or at once, for
--  an administrator with the prompt turned off).
package body Hostkit.Elevation is

   function Shell_Execute
     (Window     : System.Address;
      Operation  : System.Address;
      File       : System.Address;
      Parameters : System.Address;
      Directory  : System.Address;
      Show       : Interfaces.C.int)
      return System.Address
     with Import => True, Convention => Stdcall, External_Name => "ShellExecuteW";

   function Wide (Value : String) return Wide_String is
     (Hostkit.Windows_Paths.From_UTF_8 (Value) & Wide_Character'Val (0));

   function Available return Boolean is (True);

   function Launch (Program : String; Arguments : String_Vectors.Vector) return Boolean is
      use type System.Storage_Elements.Integer_Address;
      --  The command line after the program's own name, each argument
      --  quoted as the CRT reads it back.
      function Line return String is
         Text : Ada.Strings.Unbounded.Unbounded_String;
      begin
         for Argument of Arguments loop
            if Ada.Strings.Unbounded.Length (Text) > 0 then
               Ada.Strings.Unbounded.Append (Text, ' ');
            end if;
            Ada.Strings.Unbounded.Append
              (Text, Hostkit.Windows_Command_Line.Quote_Argument (Ada.Strings.Unbounded.To_String (Argument)));
         end loop;
         return Ada.Strings.Unbounded.To_String (Text);
      end Line;

      Verb           : aliased constant Wide_String := Wide ("runas");
      File           : aliased constant Wide_String := Wide (Program);
      Arguments_Line : aliased constant Wide_String := Wide (Line);
      Result         : System.Address;
   begin
      if Program = "" then
         return False;
      end if;
      Result :=
        Shell_Execute
          (Window     => System.Null_Address,
           Operation  => Verb'Address,
           File       => File'Address,
           Parameters => Arguments_Line'Address,
           Directory  => System.Null_Address,
           Show       => 1);  --  SW_SHOWNORMAL
      --  Above 32 is success (ShellExecuteW's documented convention).
      return System.Storage_Elements.To_Integer (Result) > 32;
   end Launch;

end Hostkit.Elevation;
