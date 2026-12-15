separate (Hostkit.Mounts)
--  No drive letters here, so none is mapped to a share.
function Network_Share (Path : String) return String is
   pragma Unreferenced (Path);
begin
   return "";
end Network_Share;
