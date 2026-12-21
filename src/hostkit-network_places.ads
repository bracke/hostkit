--  Reaching a folder on another machine: an address such as
--  smb://server/share or sftp://user@server/path made into a folder this
--  host's own file calls can read. How differs with the host, so each has a
--  body of its own; what an address is, and what is remembered, is the
--  consumer's.
package Hostkit.Network_Places is

   type Connect_Status is
     (Connected,
      --  This host has no way to reach an address of this kind.
      Not_Supported,
      --  It tried and could not: the server, the share, the password.
      Failed);

   --  Make Address a local folder, asking for a password the way the host
   --  does (its own dialog). It may wait on that dialog for minutes: call it
   --  off the user interface's thread.
   --
   --  Linux: the desktop's kio-fuse (KDE), through its D-Bus service, else
   --  GVfs (gio mount, then gio info for the folder it gives). macOS:
   --  AppleScript's mount volume, which mounts under /Volumes. Windows: an
   --  smb address as the \\server\share path, connected with
   --  WNetAddConnection2W, which shows the Windows credential dialog when the
   --  share wants one.
   --
   --  @param Address A URL: smb://, sftp://, ftp://, dav://, nfs:// and so
   --    on; which ones work is the host's.
   --  @param Folder The local folder it is reached at, when Connected.
   --  @param Detail What the host said, when it Failed; else "".
   --  @return What became of it.
   function Connect
     (Address : String;
      Folder  : out UString;
      Detail  : out UString)
      return Connect_Status;

end Hostkit.Network_Places;
