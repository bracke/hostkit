separate (Hostkit.Fs)
function Move_Exclusive (Source, Target : String) return Boolean is
   package CS renames Interfaces.C.Strings;
   From, To : CS.chars_ptr := CS.Null_Ptr;
   Moved_Entry : Boolean;
begin
   if Source = "" or else Target = "" or else
     (for some C of Source => C = ASCII.NUL) or else (for some C of Target => C = ASCII.NUL)
   then
      return False;
   end if;
   From := CS.New_String (Source);
   To := CS.New_String (Target);
   Moved_Entry := Rename_No_Replace (From, To) = 0;
   CS.Free (From);
   CS.Free (To);
   return Moved_Entry;
exception
   when Storage_Error =>
      CS.Free (From);
      CS.Free (To);
      raise;
end Move_Exclusive;
