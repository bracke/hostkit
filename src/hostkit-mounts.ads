with Ada.Containers.Vectors;

--  The mounted filesystems, as the host lists them.
--
--  Linux keeps the table in /proc/mounts: one line per mount -- source, mount
--  point, type, options -- with a space or a backslash in a field written as an
--  octal escape (\040). Windows has drive letters instead, and macOS volumes
--  under /Volumes; neither keeps such a table, so there the list is empty and a
--  caller finds volumes by their own folders. An empty table is "this host does
--  not say", never "nothing is mounted".
package Hostkit.Mounts is

   --  One mounted filesystem.
   type Mount is record
      --  What is mounted: a block device (/dev/sdb1), a share
      --  (//server/share), or a name for a pseudo filesystem (proc, tmpfs).
      Source          : UString;
      --  Where, with its escapes decoded.
      Mount_Point     : UString;
      --  The filesystem type (ext4, vfat, cifs, fuse.sshfs, ...).
      Filesystem_Type : UString;
      --  The mount options, comma-separated, as listed.
      Options         : UString;
   end record;

   package Mount_Vectors is new Ada.Containers.Vectors (Positive, Mount);

   --  The mounts in the order the host lists them; empty where it keeps no
   --  table (Windows, macOS) or the table cannot be read.
   --
   --  @return The mounts.
   function Table return Mount_Vectors.Vector;

   --  The mount at exactly Mount_Point in Mounts.
   --
   --  @param Mounts A table, from Table.
   --  @param Mount_Point Absolute path of a mount point.
   --  @param Found Set to whether there is one.
   --  @return It, when Found.
   function Find (Mounts : Mount_Vectors.Vector; Mount_Point : String; Found : out Boolean) return Mount;

   --  Whether the block device Source (/dev/sdb1, /dev/nvme0n1p2) sits on a
   --  removable disk, as Linux's /sys/block/<disk>/removable says. Known is
   --  False where the host does not say (another host, a share, a device
   --  sysfs does not list): then the answer is False, which is not "fixed".
   --
   --  @param Source A mount's source.
   --  @param Known Set to whether the host answered.
   --  @return True when the disk is removable.
   function Removable (Source : String; Known : out Boolean) return Boolean;

   --  Whether a filesystem type is the system's own, not a volume a person
   --  stores files on: proc, sysfs, cgroup, tmpfs, overlay and the like, or
   --  no type at all.
   --
   --  @param Filesystem_Type A mount's type, as Table lists it.
   --  @return True for a pseudo or system-internal filesystem.
   function Is_Pseudo (Filesystem_Type : String) return Boolean;

   --  Whether a filesystem type reaches across the network: NFS, SMB/CIFS,
   --  SSH, WebDAV, AFP, 9p, a gvfs share.
   --
   --  @param Filesystem_Type A mount's type, as Table lists it.
   --  @return True for a network filesystem.
   function Is_Network (Filesystem_Type : String) return Boolean;

   --  Whether a mount reaches across the network: a network filesystem type
   --  (Is_Network), or a mount point that is itself a UNC path (//server or
   --  \\server), which names a share whatever its type says.
   --
   --  @param Filesystem_Type A mount's type, as Table lists it.
   --  @param Mount_Point The mount's mount point.
   --  @return True for a network mount.
   function Is_Network (Filesystem_Type : String; Mount_Point : String) return Boolean;

   --  Whether Path lies on a network drive or share, decided without asking
   --  the network: a UNC path (\\server\share), or on Windows a drive letter
   --  mapped to a share (GetDriveType, which reads only the local mapping).
   --  A caller lists such a place without looking at it: a disconnected
   --  share answers anything only after Windows has tried to reconnect, tens
   --  of seconds each. False on hosts without drive letters.
   --
   --  @param Path An absolute path.
   --  @return True when Path is on a network drive or share.
   function Is_Network_Path (Path : String) return Boolean;

   --  The share a Windows drive letter is mapped to (\\server\share), read
   --  from the local list of connections without asking the network: a
   --  remembered drive whose server is away still answers. "" for a path
   --  that is not on a mapped drive, and on hosts without drive letters.
   --
   --  @param Path An absolute path ("Z:\", "Z:\folder").
   --  @return The share's name, or "".
   function Network_Share (Path : String) return String;

   --  The path that names the root of the whole filesystem tree: "/" on
   --  Linux and macOS. "" where there is none: on Windows "/" is
   --  drive-relative, the root of whatever drive the process sits on, and
   --  the drives (Volume_Places) are the roots; on a host this crate does
   --  not know, it cannot tell.
   --
   --  @return The filesystem root, or "".
   function Filesystem_Root return String;

   --  Where this host puts volumes: a drive's root, a folder whose every
   --  entry is a mounted volume, or one whose entries are users' such folders.
   type Volume_Place_Kind is (Drive_Root, Volumes_Folder, User_Volumes_Folder);

   type Volume_Place is record
      Path : UString;
      Kind : Volume_Place_Kind := Volumes_Folder;
   end record;

   type Volume_Place_List is array (Positive range <>) of Volume_Place;

   --  The places this host's conventions put volumes, each host its own:
   --  /mnt, /media and /run/media on Linux; /Volumes and /System/Volumes on
   --  macOS; the root of every drive Windows has, removable and optical
   --  ones only with a medium in. The folders are listed whether or not they
   --  exist; a caller looks.
   --
   --  @return The places, in the order a file manager shows them.
   function Volume_Places return Volume_Place_List;

end Hostkit.Mounts;
