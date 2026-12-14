separate (Hostkit.Mounts)
--  No drive letters here: only a UNC path names a share by its spelling.
function Is_Network_Path (Path : String) return Boolean is
begin
   return Path'Length >= 2
     and then Path (Path'First) in '/' | '\'
     and then Path (Path'First + 1) in '/' | '\'
     and then Path'Length >= 3
     and then Path (Path'First + 2) not in '/' | '\' | '?' | '.';
end Is_Network_Path;
