with GNAT.OS_Lib;

--  Reading a file only when it is a regular file, and writing a sparse copy.
--
--  Opening and then asking "is this a regular file?" of the path is two
--  questions about what may be two different files: a FIFO swapped in between
--  hangs the reader, a link swapped in sends it elsewhere. Here the open is
--  the check -- the descriptor that comes back is asked what it is -- and
--  every host does that differently: Linux opens without following and asks
--  statx of the descriptor, macOS asks fstat, Windows opens the reparse point
--  itself and asks GetFileInformationByHandle before handing the handle to the
--  C runtime.
package Hostkit.Regular_Files is

   --  Open only a regular file. When Follow_Links is False, inspect the entry
   --  itself and refuse symbolic links. Supported is False only on hosts that
   --  cannot provide the required no-follow primitive.
   --  @param Path File to open.
   --  @param Follow_Links Whether a final symbolic link may be followed.
   --  @param Supported False only when the host lacks the requested primitive.
   --  @return Open descriptor, or Invalid_FD on refusal or failure.
   function Open_Read
     (Path         : String;
      Follow_Links : Boolean;
      Supported    : out Boolean) return GNAT.OS_Lib.File_Descriptor;

   --  Open an existing regular file for writing over what it holds: nothing is
   --  cut off, and a write goes to the bytes already there, from the first on.
   --  A symbolic link is refused, not followed.
   --   Path File to open.
   --   Open descriptor, or Invalid_FD on refusal or failure, and always
   --  on a host that cannot open without following.
   function Open_In_Place (Path : String) return GNAT.OS_Lib.File_Descriptor;

   --  Have the host let go of what it keeps of a regular file in memory, so
   --  that the next read comes from the device: for a check of what was
   --  really written. The caller has the file's bytes on the device first
   --  (Hostkit.Durability); what is still to be written may be kept. A link
   --  is not followed. It is a request: a host, a file system or another
   --  program that has the file open may keep it all the same, and nothing
   --  says so. Linux is told with posix_fadvise, macOS with msync's
   --  MS_INVALIDATE; Windows drops a file's pages as it is opened without
   --  buffering.
   --  @param Path The file.
   procedure Forget_Cached (Path : String);

   --  Create a file at Path and open it for writing, refusing anything
   --  already there -- as GNAT.OS_Lib.Create_New_File does (O_CREAT, O_EXCL,
   --  O_WRONLY, binary), but past GNAT's path limit, which on Windows refuses
   --  a path past 260 characters before Windows is asked.
   --
   --  With O_EXCL nothing at Path is followed: a link there, dangling or not,
   --  is a refusal like any other entry. The descriptor is not inherited by a
   --  program this one starts (O_CLOEXEC, _O_NOINHERIT), where GNAT's is.
   --  POSIX opens with Mode less the creation mask; Windows opens the \\?\
   --  form with _wopen, and has only the owner's write bit of Mode to read: a
   --  file without it is made read-only. The descriptor is the C runtime's on
   --  every host, for GNAT.OS_Lib.Write and Close, Skip_Zeros and
   --  Finish_Sparse, and Hostkit.Durability.Sync_Descriptor.
   --
   --  Encrypted asks for a file the file system encrypts (Windows' EFS) from
   --  its creation, so that a copy of an encrypted file never holds its bytes
   --  in the clear, not even for a moment: Windows creates it with
   --  FILE_ATTRIBUTE_ENCRYPTED, and refuses (errno set) where the volume made
   --  it anything else -- a FAT stick, a share without EFS -- rather than
   --  hand back a plaintext file. Other hosts have no such attribute and
   --  ignore it.
   --
   --  @param Path File to create.
   --  @param Mode Permission bits for the new file.
   --  @param Encrypted Whether the file must be encrypted from creation.
   --  @return Open descriptor, or Invalid_FD when something is there or the
   --    host refused.
   function Create_New
     (Path      : String;
      Mode      : Natural := 8#644#;
      Encrypted : Boolean := False) return GNAT.OS_Lib.File_Descriptor;

   --  Advance a sparse output without physically writing Count zero bytes.
   --  Windows marks the file sparse the first time (FSCTL_SET_SPARSE), and
   --  answers False on a volume that has no sparse files, where the caller
   --  writes the zeros instead.
   --  @param Descriptor Open output descriptor.
   --  @param Count Number of zero bytes represented by the hole.
   --  @return True when the host advanced the sparse output.
   function Skip_Zeros
     (Descriptor : GNAT.OS_Lib.File_Descriptor;
      Count      : Integer) return Boolean;

   --  Materialize the final sparse extent at the descriptor's current offset:
   --  the file ends there, and a trailing hole stays a hole (Windows sets the
   --  end of file rather than writing zeros up to it).
   --  @param Descriptor Open sparse output descriptor.
   --  @return True when the final file length was established.
   function Finish_Sparse (Descriptor : GNAT.OS_Lib.File_Descriptor) return Boolean;

end Hostkit.Regular_Files;
