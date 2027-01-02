with Ada.Calendar;
with Ada.Directories;
with Ada.Streams;
with Ada.Streams.Stream_IO;
with Ada.Strings.Unbounded;
with Ada.Text_IO;
with Interfaces;

--  Facts about a path that the host answers differently -- and that GNAT gets wrong on
--  Windows without saying so.
package Hostkit.Fs is

   --  Is this path a link?
   --
   --  GNAT.OS_Lib.Is_Symbolic_Link answers False for every path on Windows: it wants an
   --  lstat, and there is none, so it says "not a link" rather than "I cannot tell".
   --  That made every link invisible -- to a file manager that showed none, and to a
   --  Delete_Tree that followed them out of the tree it was deleting.
   --
   --  Windows has links: a symbolic link and a junction are both reparse points, and
   --  that is what is asked here.
   function Is_Link (Path : String) return Boolean;

   --  Whether the host marks the entry at Path hidden by more than a leading
   --  dot in its name: FILE_ATTRIBUTE_HIDDEN on Windows (desktop.ini,
   --  NTUSER.DAT, System Volume Information), UF_HIDDEN on macOS (~/Library).
   --  Linux has only the dot, so it answers False without asking.
   function Is_Hidden (Path : String) return Boolean;

   --  What an entry is, as Ada.Directories.Kind reads it on this host.
   type Entry_Kind is (Missing_Entry, Directory_Entry, Ordinary_File_Entry, Special_File_Entry);

   --  What Path names, as Ada.Directories.Kind says it, without its limits:
   --  GNAT's Windows runtime cannot ask about a path past 260 characters or
   --  a name past 256, where this asks with the \\?\ form. Windows reads a
   --  link as itself, as GNAT does there; POSIX follows it. A device -- a
   --  FIFO or a character device such as /dev/null, or Windows' NUL, CON
   --  or a \\.\ name -- is Special_File_Entry.
   --
   --  @param Path Path to look at.
   --  @return Its kind, or Missing_Entry when Path names nothing, is empty,
   --    or cannot be asked about.
   function Kind_Of (Path : String) return Entry_Kind;

   --  Whether nothing at all is at Path -- no entry, and no link (dangling
   --  or not) in its place -- told apart from the host not saying. Kind_Of
   --  and Is_Link answer Missing_Entry and False for both; a caller that
   --  takes "gone" as done (a removal it need not retry) must ask this.
   --
   --  POSIX asks lstat (statx without following on Linux); Windows asks
   --  GetFileAttributesExW of the long form, which reads a link as itself.
   --
   --  @param Path Path to look at.
   --  @return True when nothing is there: ENOENT or ENOTDIR on POSIX, or
   --    ENAMETOOLONG for a name longer than any entry can bear; a missing
   --    file, folder or drive on Windows. False when an entry or a link is
   --    there.
   --  @exception Ada.Directories.Use_Error The host will not say (a folder on
   --    the way may not be searched, the volume refused, a device not ready,
   --    a path past PATH_MAX, a link loop on the way, a network path or share
   --    that cannot be reached -- Windows answers a sleeping server as it
   --    answers a missing one).
   function Entry_Is_Absent (Path : String) return Boolean;

   --  The size of the ordinary file at Path, as Ada.Directories.Size says it,
   --  without its limits: GNAT's Windows runtime cannot ask about a path past
   --  260 characters, where this asks with the \\?\ form.
   --
   --  POSIX asks statx (Linux) or stat and lstat (macOS). Windows asks
   --  GetFileAttributesExW, and for a symbolic link or junction to be
   --  followed opens what it points at (CreateFileW without
   --  FILE_FLAG_OPEN_REPARSE_POINT) and asks GetFileInformationByHandle.
   --
   --  @param Path The file.
   --  @param Follow_Links True to answer for what a link points at, as
   --    Ada.Directories does on POSIX; False to answer for the link itself
   --    (on POSIX its size is the length of the target text it holds; on
   --    Windows it is what the host records for the reparse point, 0).
   --  @return Its size in bytes.
   --  @exception Ada.Directories.Name_Error Nothing is there (a dangling link
   --    followed included), or what is there is no ordinary file: a
   --    directory or a special file, as Ada.Directories.Size refuses them.
   --  @exception Ada.Directories.Use_Error The host will not say (a folder on
   --    the way may not be searched, the volume refused).
   function Size_Of (Path : String; Follow_Links : Boolean := True) return Ada.Directories.File_Size;

   --  When the file or directory at Path was last written, as
   --  Ada.Directories.Modification_Time says it, without its limits -- asked
   --  as Size_Of asks.
   --
   --  The host's own instant, read in UTC: POSIX st_mtime with its
   --  nanoseconds, Windows' FILETIME (100 ns since 1601) -- each counted from
   --  its epoch made with Ada.Calendar.Formatting.Time_Of (..., Time_Zone =>
   --  0), so the answer does not move with the zone the program runs in.
   --
   --  @param Path The file or directory.
   --  @param Follow_Links True to answer for what a link points at, as
   --    Ada.Directories does on POSIX; False to answer for the link itself.
   --  @return Its modification time.
   --  @exception Ada.Directories.Name_Error Nothing is there (a dangling link
   --    followed included), or what is there is a special file, as
   --    Ada.Directories.Modification_Time refuses one.
   --  @exception Ada.Directories.Use_Error The host will not say, or its time
   --    lies outside Ada.Calendar.Time.
   function Modification_Time_Of (Path : String; Follow_Links : Boolean := True) return Ada.Calendar.Time;

   --  Whether the owner may read the entry at Path, a link followed: what
   --  GNAT.OS_Lib.Is_Owner_Readable_File answers, without its limits.
   --
   --  POSIX reads the owner's read bit (st_mode and S_IRUSR) of a stat, as
   --  GNAT does -- not access(2), so the answer is the file's, not this
   --  process's. Windows has no such bit, and asks as GNAT does: the file's
   --  security descriptor (GetSecurityInfo on a handle CreateFileW opened
   --  through the \\?\ form) checked against this process's token with
   --  AccessCheck for FILE_READ_DATA; on a network volume, where a local
   --  token says nothing about the server's accounts, whether the entry is
   --  there at all. GNAT's own answers False past 260 characters.
   --
   --  @param Path The file or directory.
   --  @return True when it may be read; False when not, or nothing is there,
   --    or the host will not say.
   function Is_Owner_Readable (Path : String) return Boolean;

   --  Whether the owner may write the entry at Path, a link followed: what
   --  GNAT.OS_Lib.Is_Owner_Writable_File answers, without its limits.
   --
   --  POSIX reads the owner's write bit (st_mode and S_IWUSR), as GNAT does.
   --  Windows asks as Is_Owner_Readable does, for FILE_WRITE_DATA and
   --  FILE_APPEND_DATA, and, as GNAT does, also answers False for an entry
   --  carrying FILE_ATTRIBUTE_READONLY (a folder too, though Windows ignores
   --  the attribute there); on a network volume the attribute alone answers.
   --
   --  @param Path The file or directory.
   --  @return True when it may be written; False when not, or nothing is
   --    there, or the host will not say.
   function Is_Owner_Writable (Path : String) return Boolean;

   --  Create a symbolic link at Link_Path pointing at Target.
   --
   --  False when the host will not: Windows needs Developer Mode or a privilege, and
   --  refusing is a normal answer there, not an error.
   function Create_Link
     (Target    : String;
      Link_Path : String)
      return Boolean;

   --  Will this host run this file?
   --
   --  GNAT.OS_Lib.Is_Executable_File answers True for every file that exists on
   --  Windows -- and for a directory. An open action pointing at a directory passed its
   --  preflight and was launched.
   --
   --  POSIX asks the mode bits. Windows does not have the concept: every ordinary file
   --  carries FILE_EXECUTE in its DACL, so the bit says nothing, and what runs is
   --  decided by the extension. A chmod +x "run.sh" is an executable on one and a plain
   --  file on the other, and both answers are right.
   function Is_Executable (Path : String) return Boolean;

   --  Will this host start this file when it is named to Spawn?
   --
   --  The narrower question, and the one a caller about to hand a name over is
   --  actually asking. Is_Executable says whether the host counts the file a
   --  program at all, and on Windows that takes in a `.ps1` and an `.msi`,
   --  which nothing starts from a name: one is read by another shell and the
   --  other by the installer, and naming either is a policy about what a
   --  consumer's language means rather than a fact about the host.
   --
   --  A `.bat` and a `.cmd` *are* started, because the host starts the command
   --  interpreter for them itself -- which is a fact about the host, and one
   --  that reading the documentation the other way round gets wrong. It was
   --  wrong here until a case on that host said otherwise.
   --
   --  The same answer as Is_Executable everywhere else, where a file with the
   --  bit set is started by the kernel and a `#!` line is the kernel's
   --  business rather than the caller's.
   --
   --  @param Path The file.
   --  @return True when Spawn could start it by name.
   function Starts_When_Named (Path : String) return Boolean;

   --  Can anyone but the owner get at this file?
   --
   --  A private key must not be. OpenSSH refuses one whose file is group- or world-readable,
   --  and this is the fact that check needs: on POSIX, whether any group or other permission
   --  bit is set (mode and 8#077#). It answers for a regular file only -- a directory's bits
   --  mean something else -- and False for anything it cannot read, so a missing file is
   --  "not exposed" rather than a spurious rejection.
   --
   --  On Windows there are no such bits; access is by ACL, and a file in the user's profile
   --  is already owner-scoped by the default ACL. This does not read the ACL, so it answers
   --  False there -- it does not enforce the check on Windows, it declines to guess.
   function Accessible_By_Others (Path : String) return Boolean;

   --  Can anyone but the owner get at this directory?
   --
   --  The same mode test (mode and 8#077#), asked separately because a directory's bits
   --  do not mean what a file's mean -- r is listing it, x is traversing it -- and
   --  because a caller wanting one is rarely asking about the other. A private tree is
   --  the case that needs it: a CA root, an ssh directory, a keyring. It answers for a
   --  directory only, and False for anything it cannot read.
   --
   --  On Windows there are no such bits; access is by ACL, and this does not read the
   --  ACL, so it answers False there -- it declines to guess rather than reporting a
   --  private directory as exposed, or an exposed one as private.
   function Directory_Accessible_By_Others (Path : String) return Boolean;

   --  Restrict Path to its owner: 0600 for a regular file, 0700 for a directory, which
   --  needs the owner's execute bit to be entered at all.
   --
   --  The usual way to do this is to spawn chmod, and that is the trouble: on Windows
   --  there is no chmod to find, so the spawn is skipped, the write goes on, and a
   --  private key ends up with whatever permissions it was created with -- silently,
   --  because a caller that spawns a tool it cannot find learns nothing from its
   --  absence. This is a call, not a spawn: it needs no PATH and it has a result.
   --
   --  @return True when the host applied it. False on Windows, where there are no mode
   --          bits and this does not write an ACL -- the caller has *not* been handed a
   --          private path, and if that matters it has to say so rather than assume.
   --          False for a path that does not exist, and for anything that is neither a
   --          regular file nor a directory.
   function Make_Private (Path : String) return Boolean;

   --  Give Path to another owner.
   --
   --  POSIX ownership is a pair of numbers and a privileged operation; Windows has
   --  no such pair, and an owner there is a SID in a security descriptor. False on
   --  Windows means it was not done, not that it succeeded silently.
   --
   --  On POSIX -1 for User or Group leaves that id as it is, as chown(2) reads
   --  it, and any chown -- even to the ids the file has -- clears the set-user-id
   --  and set-group-id bits when the caller is unprivileged (and, on Linux, the
   --  file's capabilities). Hostkit.Metadata.Set_Ownership with Keep_Id is the
   --  call that leaves a file alone when there is nothing to change.
   --  @return True when the host applied it
   function Set_Owner (Path : String; User : Integer; Group : Integer) return Boolean;

   --  Attach an extended attribute to Path.
   --
   --  Windows has alternate data streams, which are not the same thing and are not
   --  written here; this declines there rather than approximating.
   --  @return True when the host applied it
   function Set_Extended_Attribute
     (Path  : String;
      Name  : String;
      Value : Ada.Streams.Stream_Element_Array) return Boolean;

   --  Create a named pipe in the filesystem at Path.
   --
   --  A Windows named pipe lives in its own namespace, never in a directory, so
   --  there is nothing here to create and this declines.
   --  @return True when the host created one
   function Create_FIFO (Path : String; Mode : Natural) return Boolean;

   --  Create a Unix-domain socket node in the filesystem at Path.
   --
   --  Windows named pipes and Winsock sockets do not create a POSIX pathname
   --  socket, so Windows declines.
   --  @return True when the host created one
   function Create_Socket (Path : String; Mode : Natural) return Boolean;

   type Device_Kind is (Character_Device, Block_Device);

   type Special_File_Kind is
     (Not_Special,
      FIFO,
      Character_Device,
      Block_Device,
      Socket,
      Other_Special);

   type Special_File_Info is record
      Available : Boolean := False;
      Kind      : Special_File_Kind := Not_Special;
      Device    : Interfaces.Unsigned_64 := 0;
      Mode      : Natural := 0;
   end record;

   function Special_File_Info_Of (Path : String) return Special_File_Info;

   --  Create a device node at Path.
   --
   --  Device is the host's own encoding of major and minor, which differs between
   --  Linux, BSD and Solaris -- the caller decides that, because a caller reading an
   --  archive knows which layout wrote it. Windows has no device nodes in the
   --  filesystem and declines.
   --  @return True when the host created one
   function Create_Device
     (Path   : String;
      Kind   : Device_Kind;
      Device : Interfaces.Unsigned_64;
      Mode   : Natural) return Boolean;

   --  Create a second name for an existing file.
   --
   --  Unlike the rest of these, Windows does have this one: CreateHardLinkW, on a
   --  volume that supports it.
   --  @return True when Link_Path now names the same file as Target
   function Create_Hard_Link (Target : String; Link_Path : String) return Boolean;

   --  Atomically replace Target with Source (a completed temp file), on one filesystem.
   --
   --  An atomic write ends by renaming the temp file over the real one. POSIX rename does
   --  that in a single step even when Target already exists; Windows rename -- and
   --  GNAT.OS_Lib.Rename_File with it -- fails when it does, so rewriting a file that was
   --  already there reported a write failure. This asks the host for a replacing rename:
   --  rename on POSIX, MoveFileEx with MOVEFILE_REPLACE_EXISTING on Windows.
   --
   --  @return True when Target now holds what Source held and Source is gone.
   function Replace_File
     (Source : String;
      Target : String)
      return Boolean;

   --  One native, same-filesystem move that refuses any existing entry.
   --  Linux uses renameat2(RENAME_NOREPLACE), macOS renamex_np(RENAME_EXCL),
   --  and Windows MoveFileExW without replacement. Refuse when unavailable.
   --  @param Source Existing entry to move, including a symbolic link.
   --  @param Target Name to claim without a separate existence check.
   --  @return True only if the host performed the exclusive rename.
   function Move_Exclusive (Source, Target : String) return Boolean;

   --  Move Source to Target, allowing compatibility fallbacks on filesystems
   --  without an exclusive rename. Use Move_Exclusive when a concurrent
   --  creator must always win over a check followed by a plain rename.
   --  @param Source Entry to move, including symbolic links.
   --  @param Target New pathname, which must not exist.
   --  @return True on successful move.
   function Move_No_Replace (Source : String; Target : String) return Boolean;

   --  Why a no-replace move did or did not happen. Only Move_Cross_Device and
   --  Move_Unsupported say a copy and delete could stand in for the rename;
   --  Move_Refused (target exists, permission, missing source, busy, ...) says
   --  a copy would fail the same way or do something the rename refused.
   type Move_Outcome is
     (Moved,
      Move_Cross_Device,
      Move_Unsupported,
      Move_Refused);

   --  Move_No_Replace, saying why it failed.
   --  @param Source Entry to move, including symbolic links.
   --  @param Target New pathname, which must not exist.
   --  @return Moved exactly when Move_No_Replace would return True.
   function Move_No_Replace_Outcome (Source : String; Target : String) return Move_Outcome;

   --  The no-replace move Move_No_Replace_Outcome falls back to on a POSIX
   --  filesystem without a native one (NFS, SMB, most FUSE mounts): link and
   --  unlink for a non-directory, which never replaces; for a directory, or
   --  where hard links are refused, a rename after checking the target is
   --  free, so only an entry created in between could be replaced. Hosts
   --  whose native move never lacks the guarantee answer Move_Unsupported.
   --  @param Source Entry to move, including symbolic links.
   --  @param Target New pathname, which must not exist.
   --  @return Moved when Source moved and Target was free.
   function Move_Without_Native_No_Replace (Source : String; Target : String) return Move_Outcome;

   --  Read the literal target of the symbolic link (or junction) at Path.
   --
   --  POSIX has readlink. Windows has no such call: a link is a reparse point, so this
   --  opens it without following (FILE_FLAG_OPEN_REPARSE_POINT) and reads the target out
   --  of the reparse data. GNAT offers nothing here -- its own reader is a Windows stub
   --  that always fails, which made a scanner treat every Windows link as broken.
   --
   --  @return False when Path is not a link or the target cannot be read; Target is then
   --          empty and errno says why (EINVAL for an entry that is no link). On success
   --          Target holds the link's own target text, on Windows as Win32 writes a path
   --          (C:\x, \\server\share), never the NT form (\??\C:\x) a reparse point
   --          may store.
   function Read_Link_Target
     (Path   : String;
      Target : out Ada.Strings.Unbounded.Unbounded_String)
      return Boolean;

   --  Remove the link at Path -- the link itself, never what it points at.
   --
   --  A link to a directory is a link on POSIX and a directory on Windows, and the two
   --  hosts remove it with different calls: unlink there, RemoveDirectoryW here for a
   --  directory reparse point and DeleteFileW for any other. Ada.Directories.Delete_File
   --  is the file call on both, so a Windows directory symlink refused it -- and, having
   --  asked a stat that followed the link, reported the refusal as "file does not exist".
   --
   --  Not following is the point. The target is someone else's -- often deliberately
   --  outside the tree being cleared -- and a caller that followed the link would delete
   --  it. This removes a link or nothing.
   --
   --  A link is a symbolic link (or, on Windows, a junction) by what the entry
   --  says it is: a Windows reparse point of any other kind -- a OneDrive
   --  placeholder, a deduplicated file -- is the ordinary file or folder it shows as.
   --
   --  @return True when the link is gone. False when Path is not a link (a regular file
   --          or directory is left alone) or the host refused to remove it.
   function Delete_Link (Path : String) return Boolean;

   --  Remove the empty directory at Path, never anything in it. On Windows a
   --  read-only directory (a customised folder, or one a copy kept the
   --  attribute of) is refused by RemoveDirectoryW: its attribute is cleared
   --  first. A directory that is not empty is refused everywhere, and so is
   --  a symbolic link to one or a junction, with ENOTDIR, as rmdir refuses
   --  one: Delete_Link removes a link.
   --
   --  @return True when the directory is gone.
   function Delete_Empty_Directory (Path : String) return Boolean;

   --  Remove the file at Path -- or, when Path is a link, the link itself and
   --  never what it points at.
   --
   --  GNAT's Ada.Directories.Delete_File and GNAT.OS_Lib.Delete_File refuse a
   --  path past 260 characters on Windows before Windows is asked, so a file
   --  deep in a tree could be listed but not removed. POSIX unlinks (unlink
   --  never follows a link, and refuses a directory). Windows asks
   --  DeleteFileW through the \\?\ form, a read-only file having its
   --  attribute cleared first as POSIX needs no write permission on the file
   --  to remove it; a link to a directory is removed as Delete_Link removes
   --  one, with RemoveDirectoryW.
   --
   --  @param Path The file or link.
   --  @return True when it is gone. False for a directory, for nothing there,
   --    and where the host refused.
   function Delete_File (Path : String) return Boolean;

   --  Make one directory at Path, with the host's default permissions -- the
   --  creation mask applied to 0777 on POSIX (mkdir), the parent's inherited
   --  ACL on Windows (CreateDirectoryW through the \\?\ form, where GNAT's
   --  own Create_Directory refuses past 248 characters).
   --
   --  Never replaces anything: an existing entry of any kind, a directory
   --  included, is a refusal, as is a missing parent.
   --
   --  @param Path The directory to make.
   --  @return True when this call made it.
   function Create_Directory (Path : String) return Boolean;

   --  Make Path and each of its missing ancestors, as Create_Directory makes
   --  one. Ancestors are read from the text (Path_Text.Parent), so a relative
   --  Path or one with "." or ".." components is taken as the host takes it;
   --  Path_Text.Absolute first is the way to have it read otherwise.
   --
   --  @param Path The directory wanted.
   --  @return True when Path is a directory afterwards, already there or made
   --    (also by someone else meanwhile). False when a part of it is something
   --    else, or a part could not be made.
   function Create_Path (Path : String) return Boolean;

   --  Open the existing file at Path as Ada.Streams.Stream_IO.Open opens it,
   --  past GNAT's path limit.
   --
   --  GNAT's Stream_IO and Text_IO refuse a name past 260 characters on
   --  Windows with Name_Error "file name too long" (System.File_IO.Open)
   --  before Windows is asked. Here the host opens the file -- fopen on POSIX,
   --  _wfopen of the \\?\ form on Windows, both in binary mode -- and the
   --  stream is handed to Ada.Streams.Stream_IO.C_Streams.Open, which only
   --  records the name it is given: it neither checks its length nor opens it
   --  again. It does copy the name into a buffer of GNAT's path limit
   --  (Interfaces.C_Streams.max_path_len), so a longer path is recorded as ""
   --  and Ada.Streams.Stream_IO.Name answers "" for it.
   --
   --  The modes are GNAT's own: In_File reads, Out_File writes from the start
   --  without truncating, Append_File writes after the end. The file is not
   --  shared (Form "shared=no").
   --
   --  @param File A closed file; Status_Error when it is open.
   --  @param Mode How to open it.
   --  @param Path The file.
   --  @exception Ada.IO_Exceptions.Name_Error Nothing is there.
   --  @exception Ada.IO_Exceptions.Use_Error The host refused the open.
   procedure Open_Stream
     (File : in out Ada.Streams.Stream_IO.File_Type;
      Mode : Ada.Streams.Stream_IO.File_Mode;
      Path : String);

   --  Create the file at Path, or empty it when it is there, as
   --  Ada.Streams.Stream_IO.Create does -- past GNAT's path limit, as
   --  Open_Stream opens one.
   --
   --  @param File A closed file; Status_Error when it is open.
   --  @param Mode How to use it: Out_File writes, the others read as well.
   --  @param Path The file.
   --  @exception Ada.IO_Exceptions.Name_Error Its folder is not there.
   --  @exception Ada.IO_Exceptions.Use_Error The host refused the create.
   procedure Create_Stream
     (File : in out Ada.Streams.Stream_IO.File_Type;
      Mode : Ada.Streams.Stream_IO.File_Mode := Ada.Streams.Stream_IO.Out_File;
      Path : String);

   --  Open the existing file at Path as Ada.Text_IO.Open opens it, past
   --  GNAT's path limit, as Open_Stream opens one: fopen, or _wfopen in text
   --  mode on Windows, so line ends are translated there as GNAT translates
   --  them, and the stream handed to Ada.Text_IO.C_Streams.Open.
   --
   --  Out_File empties the file, as Ada.Text_IO.Open does. The file's wide
   --  character encoding is the program's default (no WCEM form is read),
   --  and Ada.Text_IO.Name answers "" for a path past GNAT's limit.
   --
   --  @param File A closed file; Status_Error when it is open.
   --  @param Mode How to open it.
   --  @param Path The file.
   --  @exception Ada.IO_Exceptions.Name_Error Nothing is there.
   --  @exception Ada.IO_Exceptions.Use_Error The host refused the open.
   procedure Open_Text
     (File : in out Ada.Text_IO.File_Type;
      Mode : Ada.Text_IO.File_Mode;
      Path : String);

   --  Create the file at Path, or empty it when it is there, as
   --  Ada.Text_IO.Create does -- past GNAT's path limit, as Open_Text opens
   --  one.
   --
   --  @param File A closed file; Status_Error when it is open.
   --  @param Mode How to use it: Out_File writes, the others read as well.
   --  @param Path The file.
   --  @exception Ada.IO_Exceptions.Name_Error Its folder is not there.
   --  @exception Ada.IO_Exceptions.Use_Error The host refused the create.
   procedure Create_Text
     (File : in out Ada.Text_IO.File_Type;
      Mode : Ada.Text_IO.File_Mode := Ada.Text_IO.Out_File;
      Path : String);

   type Delete_Tree_Outcome is
     (Tree_Deleted,
      Tree_Delete_Failed,
      Tree_Delete_Unsupported);

   --  Remove Path and everything below it without ever following a symbolic
   --  link or reparse point. Traversal is anchored to open directory handles
   --  and entry identities so replacing a child during deletion cannot redirect
   --  the operation outside the requested tree. On POSIX hosts the walk never
   --  crosses into another mounted filesystem: an entry on another mount than
   --  its folder -- Path itself included -- is refused with EXDEV, rather than
   --  emptying what is mounted there (Linux tells mounts by statx's mount id
   --  where the kernel gives one, Linux_Abi.Crosses_Mount; otherwise, and on
   --  macOS, by device). A failure leaves errno saying why, as the failing
   --  call set it.
   function Delete_Tree_No_Follow (Path : String) return Delete_Tree_Outcome;

   --  Resolve Path to its canonical absolute form, following symbolic links and
   --  reparse points -- POSIX realpath, Windows GetFinalPathNameByHandleW.
   --  Ada.Directories.Full_Name cannot be used: on POSIX it resolves links, but on
   --  Windows it is GetFullPathName (purely lexical, does not follow reparse points).
   --  @return Empty string if Path cannot be resolved; otherwise the resolved path
   --          (on Windows with the \\?\ and \\?\UNC\ prefix stripped). On POSIX
   --          a path that is not all there -- a missing part, a dangling link, a
   --          loop of links -- cannot be resolved. Windows answers for those too,
   --          and callers that compare roots rely on it: a missing leaf is joined to
   --          its resolved folder, a dangling link is followed by the text it holds,
   --          and a loop answers with its lexically smallest member. A caller that
   --          needs one meaning on every host asks Canonical_Path.
   function Real_Path (Path : String) return String;

   --  Path's canonical absolute form when every part of it is there: links and
   --  reparse points followed, as Real_Path follows them, the same answer on
   --  every host.
   --  @return The resolved path, or "" when Path is not all there (a missing
   --          part, a dangling link, a loop of links) or the host will not say.
   function Canonical_Path (Path : String) return String;

   type Read_Beneath_Outcome is
     (Read_Done,
      --  Path is absolute, climbs with "..", or a link or reparse point lies
      --  on the way: not read.
      Read_Outside,
      --  Some part of Path is not there, or a part before the last is no
      --  directory.
      Read_Missing,
      --  Path names a directory, a device, a pipe: no ordinary file.
      Read_Not_File,
      --  The file holds more than Most bytes.
      Read_Too_Large,
      Read_Failed,
      Read_Unsupported);

   --  Read the ordinary file at Path, relative to Root, without following a
   --  symbolic link or reparse point anywhere below Root -- the file itself
   --  or any directory on the way.
   --
   --  Checking first and reading after cannot do this: a directory on the
   --  way swapped for a link between the two is followed by the read. Here
   --  the check is the open. POSIX walks from a descriptor of Root, one part
   --  at a time, with openat and O_NOFOLLOW, so each part is looked up in the
   --  directory already held. Windows opens each part as itself
   --  (FILE_FLAG_OPEN_REPARSE_POINT), refuses a reparse point, and holds
   --  every directory on the way open without FILE_SHARE_DELETE until the
   --  read is done, so none can be renamed or replaced meanwhile.
   --
   --  Root itself is resolved once, links and all: it is the caller's.
   --  Parts are split at '/' (and '\' on Windows); empty and "." parts are
   --  skipped, ".." is refused, as is ':' on Windows (a stream or a drive).
   --
   --  @param Most The largest file read, in bytes.
   --  @param Text The file's bytes, one Character each; empty unless Read_Done.
   procedure Read_Beneath
     (Root    : String;
      Path    : String;
      Most    : Natural;
      Text    : out Ada.Strings.Unbounded.Unbounded_String;
      Outcome : out Read_Beneath_Outcome);

   --  The host's directory for temporary/scratch files, without a trailing
   --  separator. On POSIX this is $TMPDIR, else /tmp. On Windows it is
   --  GetTempPathA, which consults TMP/TEMP/USERPROFILE and falls back to the
   --  Windows directory -- so it is valid even when the process environment
   --  carries no temp variable (a spawned tool often has none), unlike reading
   --  %TEMP% directly. Never empty.
   --  This program's own executable, in full.
   --
   --  Not argv[0], which is whatever the caller passed: a relative path that
   --  stops meaning anything once the program changes directory, a bare name
   --  that a PATH search may resolve to a different program of the same name,
   --  or the link rather than what it points at. A program that finds its data
   --  files beside itself is asking a question with an exact answer, and every
   --  host has one -- /proc/self/exe, _NSGetExecutablePath, GetModuleFileNameW.
   --
   --  @return The path, or "" where the host will not say.
   function Own_Executable return String;

   --  What to start to run this very program again.
   --
   --  Own_Executable, save where the file this process was started from has
   --  been removed or replaced (a package upgrade, a rebuild): on Linux it is
   --  then /proc/self/exe, the program still running, which starts while no
   --  file is at the path or half of a new one is, and never starts another
   --  version. A path to start a program by from this process only, not one to
   --  show, store or hand to another program.
   --
   --  @return The path to start, or "" where the host will not say.
   function Own_Program return String;

   --  The directory holding this program's own executable, or "" with it.
   function Own_Executable_Directory return String;

   --  The character this host writes between path segments.
   --
   --  Windows accepts both and writes a backslash; everywhere else it is a
   --  forward slash. Asked rather than assumed because a path built with the
   --  wrong one is the kind of mistake that works until it does not: the Win32
   --  file calls take either, so a forward slash survives until something
   --  shows the path to a person or hands it to a tool that does not.
   function Separator return Character;

   --  The suffix this host supplies for itself when a program is named
   --  without one.
   --
   --  "" on POSIX, where a program is its file name and nothing is added.
   --  ".exe" on Windows, where the loader appends exactly that to a name with
   --  no extension -- which is why `run ("git")` starts `git.exe` there and
   --  why a caller offering a name to a user should take it off again.
   --
   --  Not the whole of PATHEXT. A `.bat` or a `.cmd` is run by the command
   --  interpreter rather than by the loader, so its name has to be written
   --  out; this is only the one suffix a name may leave off.
   --
   --  @return The suffix, with its dot, or "".
   function Executable_Suffix return String;

   --  The path of the device that reads as nothing and swallows what is
   --  written to it.
   --
   --  For a caller that must give a program a stream and has none to give: a
   --  job started into the background on a host with no job control cannot
   --  share the keyboard with the shell that started it, and a program whose
   --  input is this reads end-of-file rather than racing for keystrokes.
   --
   --  A path rather than an open descriptor, because a caller opens it the way
   --  it opens any other file and closes it the same way. Every host this
   --  crate supports has one; "" would mean a host that does not, and a caller
   --  finding "" must not open it.
   --
   --  @return "/dev/null", "NUL", or "" on a host without one.
   function Null_Device return String;

   --  The permissions this host takes *away* from files a program creates.
   --
   --  POSIX calls it the umask, and every shell exposes it because it is the
   --  one setting that decides whether the file a script just wrote can be
   --  read by anybody else. It is per process and inherited by children, which
   --  is why a shell has to be able to set it rather than hand each caller a
   --  mode.
   --
   --  Windows has no such thing. Permissions there come from the ACL a
   --  directory hands down, and there is no per-process subtraction to read or
   --  to set -- so both of these answer False there rather than inventing a
   --  number. A caller that needs a file to be private on every host asks
   --  Restrict_To_Owner about the file it just made; that question has an
   --  answer everywhere, and this one does not.
   --
   --  @param Value The mask, as the host's own bits.
   --  @return False where this host has no creation mask.
   function Creation_Mask (Value : out Natural) return Boolean;

   --  Set it, and say what it was.
   --
   --  One call, because POSIX has one call: umask() sets and returns the
   --  previous value together, and a read-then-write pair would be a window in
   --  which another thread's file got the wrong permissions.
   --
   --  @param Value The new mask.
   --  @param Previous What it was, when this returns True.
   --  @return False where this host has no creation mask.
   function Set_Creation_Mask
     (Value : Natural; Previous : out Natural) return Boolean;

   --  The character this host writes between the entries of a search path.
   --
   --  A colon on POSIX and a semicolon on Windows, where a colon is part of a
   --  drive letter and could not be a separator at all. A consumer splitting
   --  PATH has to ask: the two hosts differ, and a split on the wrong one
   --  turns `C:\Windows` into two directories that do not exist.
   --
   --  @return The delimiter.
   function Search_Path_Delimiter return Character;

   --  Join two path segments the way this host writes them.
   --
   --  Ada.Directories.Compose looks like the portable answer and is not: its
   --  Name is a *simple* name, so composing a multi-segment tail is not what
   --  it is for, and what it does with one is not something to rely on. This
   --  takes either side as it finds it, joins with one separator, and returns
   --  the other side alone when one is empty.
   --
   --  @param Base Leading part, possibly empty.
   --  @param Part Trailing part, possibly empty.
   --  @return The two joined by exactly one separator.
   function Join (Base : String; Part : String) return String
   is (if Base = "" then Part
       elsif Part = "" then Base
       elsif Base (Base'Last) = '/' or else Base (Base'Last) = '\'
       then Base & Part
       else Base & Separator & Part);

   --  Whether C separates path components here: '/' everywhere, and '\'
   --  where it is the host's separator (on POSIX it is a filename byte).
   --
   --  @param C Character to test.
   --  @return True when C is a separator.
   function Is_Separator (C : Character) return Boolean is (C = '/' or else C = Separator);

   --  How long Path's drive root is: 3 for "C:\" or "C:/", else 0. Text
   --  only, on any host: a Windows path read elsewhere still has one.
   --
   --  @param Path Path to look at.
   --  @return 3 when Path starts with a drive letter, a colon and a slash.
   function Drive_Root_Length (Path : String) return Natural is
     (if Path'Length >= 3
        and then Path (Path'First + 1) = ':'
        and then Path (Path'First + 2) in '/' | '\'
      then 3 else 0);

   --  Whether Path starts the way a Windows path does: with a drive root
   --  ("C:\", "C:/") or a share's two backslashes ("\\server"). Text only,
   --  on any host.
   --
   --  @param Path Path to look at.
   --  @return True for a drive root or a UNC prefix.
   function Has_Windows_Root (Path : String) return Boolean is
     (Drive_Root_Length (Path) > 0
      or else (Path'Length >= 2 and then Path (Path'First) = '\' and then Path (Path'First + 1) = '\'));

   --  Whether Child is Parent or lies under it, compared as text: Parent's
   --  last component must end where Child has a separator, so /a/bc is not
   --  under /a/b. A Parent that ends in a separator (a root) holds every
   --  longer path that starts with it. Normalising both (resolving links,
   --  making them absolute) is the caller's choice.
   --
   --  @param Child Candidate path.
   --  @param Parent Candidate ancestor.
   --  @return True when Child is Parent or a descendant of it.
   function Is_Same_Or_Inside (Child : String; Parent : String) return Boolean is
     (Child /= "" and then Parent /= ""
      and then (Child = Parent
                or else (Child'Length > Parent'Length
                         and then Child (Child'First .. Child'First + Parent'Length - 1) = Parent
                         and then (Is_Separator (Parent (Parent'Last))
                                   or else Is_Separator (Child (Child'First + Parent'Length))))));

   --  Path as it reads once From has moved to To: From itself becomes To, a
   --  path inside From keeps its tail, and any other path is unchanged.
   --
   --  @param Path The path to rebase.
   --  @param From Where the tree was.
   --  @param To Where it is now.
   --  @return The rebased path.
   function Rebase (Path : String; From : String; To : String) return String is
     (if Is_Same_Or_Inside (Path, From) then To & Path (Path'First + From'Length .. Path'Last) else Path);

   --  The process's current directory, however long: getcwd on POSIX with a
   --  buffer grown until it fits, GetCurrentDirectoryW on Windows with the
   --  length it asks for. Ada.Directories.Current_Directory goes through
   --  GNAT's path-limited buffer.
   --
   --  @return The directory, or "" where the host will not say (it was
   --    removed, or a part of it may no longer be read).
   function Current_Directory return String;

   --  This user's home directory.
   --
   --  HOME is a convention a process can be started without; the host has a
   --  record -- getpwuid on POSIX, the profile folder on Windows -- and that is
   --  the fallback here. Empty only where neither will say, which is worth
   --  telling apart from "the home directory is the current directory".
   function Home_Directory return String;

   --  Another user's home directory, by name.
   --
   --  What `~other` means in a shell, and the reason a shell cannot work it
   --  out for itself: the answer is in the host's user database, which is
   --  getpwnam on POSIX and nothing at all on Windows -- a Windows profile
   --  folder belongs to whoever is logged in, and there is no supported way to
   --  ask where another account's lives without their credentials.
   --
   --  Empty for a user this host does not know and empty on a host that cannot
   --  answer, which a caller must not read as "the current directory": a shell
   --  expanding `~someone` leaves the text alone when this says nothing, so a
   --  path that was meant literally survives.
   --
   --  @param User The account name, as the host spells it.
   --  @return The home directory, or "" where there is no answer.
   function Home_Directory_Of (User : String) return String;

   --  Where this host keeps per-user application data: %APPDATA% on Windows,
   --  ~/Library/Application Support on macOS, $XDG_DATA_HOME or ~/.local/share
   --  elsewhere. The three are not interchangeable and nothing but the host
   --  knows which one applies.
   function Application_Data_Directory return String;

   --  A folder this host gives its user besides the mounted volumes.
   type User_Place_Kind is
     (Home_Place,
      --  The home: HOME, the Windows profile folder.
      Drive_Place,
      --  A Windows drive's root: the profile's drive, the system drive.
      Profile_Place,
      --  HOMEDRIVE and HOMEPATH, which can name a folder apart from the home.
      Network_Place,
      --  The Windows home share (HOMESHARE).
      Cloud_Place,
      --  A synchronised cloud folder (OneDrive).
      Desktop_Mounts_Parent);
      --  The folder the desktop's own mounts appear under (gvfs).

   type User_Place is record
      Path : Ada.Strings.Unbounded.Unbounded_String;
      Kind : User_Place_Kind := Home_Place;
   end record;

   type User_Place_List is array (Positive range <>) of User_Place;

   --  The folders this host's conventions give the current user, in the
   --  order a file manager lists them: each host its own -- the Windows
   --  profile variables are not read elsewhere, nor the freedesktop mount
   --  locations off Linux. Not checked for existence; a caller lists those
   --  that are there.
   --
   --  @return The places; empty where the host names none.
   function User_Places return User_Place_List;

   type Path_List is array (Positive range <>) of Ada.Strings.Unbounded.Unbounded_String;

   --  Where this desktop keeps its application entries' data folders, most
   --  important first: on Linux the freedesktop base directories --
   --  $XDG_DATA_HOME (else ~/.local/share), then $XDG_DATA_DIRS (else
   --  /usr/local/share and /usr/share) -- whose applications folders hold the
   --  .desktop files, so a Flatpak's or a Snap's apps are found as the
   --  desktop finds them. Absolute folders only, each once.
   --
   --  @return The base folders; empty on a host without such entries.
   function Application_Data_Directories return Path_List;

   --  Where this host keeps font files, the system's folders first and then
   --  the current user's -- where a font installed without administrator
   --  rights lands. On Windows the Fonts known folder (SHGetKnownFolderPath
   --  of FOLDERID_Fonts, else %WINDIR%\Fonts) and the per-user
   --  %LOCALAPPDATA%\Microsoft\Windows\Fonts; on macOS /System/Library/Fonts,
   --  /Library/Fonts and ~/Library/Fonts; elsewhere fontconfig's defaults,
   --  /usr/share/fonts and /usr/local/share/fonts, then $XDG_DATA_HOME/fonts
   --  (else ~/.local/share/fonts) and ~/.fonts. No drive letter or prefix is
   --  assumed. Not checked for existence; a caller looks in those that are
   --  there.
   --
   --  @return The folders, each once; empty on a host that names none.
   function Font_Directories return Path_List;

   --  Where this host keeps per-user caches -- regenerable data that may be
   --  deleted behind the program's back without losing anything.
   --
   --  A different place from Application_Data_Directory on every host, and the
   --  difference has consequences rather than being tidiness: %LOCALAPPDATA%
   --  rather than %APPDATA% because the roaming profile is copied between
   --  machines at login and nobody wants a thumbnail cache travelling with it;
   --  ~/Library/Caches rather than Application Support because the first is
   --  excluded from backups and the second is not; $XDG_CACHE_HOME rather than
   --  $XDG_DATA_HOME for the same reason the specification separates them.
   --
   --  Putting a cache in the data directory works, right up until the user
   --  restores a backup or signs in on another machine.
   --
   --  @return The directory, or "" where the host will not say.
   function Cache_Directory return String;

   --  Where this host keeps per-user configuration -- what the user chose, which
   --  is the one of these three that cannot be regenerated if it is lost.
   --
   --  On Linux this is a different place from the data directory
   --  ($XDG_CONFIG_HOME, not $XDG_DATA_HOME); on Windows and macOS it is the same
   --  place. That is exactly why a caller should not work it out itself: whether
   --  the host separates configuration from data is the host's business, and a
   --  program that hard-codes ~/.config gets it right on one host in three.
   --
   --  Roaming is correct here, unlike for a cache: %APPDATA% rather than
   --  %LOCALAPPDATA%, because what the user chose should follow them to another
   --  machine.
   --
   --  macOS answers ~/Library/Application Support rather than
   --  ~/Library/Preferences deliberately. Preferences is for the plists
   --  NSUserDefaults manages; writing a hand-editable text file into it puts it
   --  where the system expects to own the contents.
   --
   --  @return The directory, or "" where the host will not say.
   function Config_Directory return String;

   --  Where the user's templates are: the files a new file may start as. Each
   --  host its own: on Linux what the desktop calls it, in the user's
   --  language (XDG_TEMPLATES_DIR in user-dirs.dirs, else ~/Templates); on
   --  Windows the profile's Templates folder; on macOS, which has none of its
   --  own, ~/Templates. Not checked for existence.
   --
   --  @return The directory, or "" where the host says there is none.
   function Templates_Directory return String;

   --  Where files the user fetched from the network go by default: on Linux
   --  what the desktop calls it, in the user's language (XDG_DOWNLOAD_DIR in
   --  user-dirs.dirs, else ~/Downloads); on Windows the known folder
   --  FOLDERID_Downloads, wherever the user moved it (else the profile's
   --  Downloads); on macOS ~/Downloads. Not checked for existence.
   --
   --  @return The directory, or "" where the host says there is none.
   function Downloads_Directory return String;

   --  Where this host keeps per-user logs -- what a program wrote down about
   --  what went wrong, for the user (or whoever helps them) to read later.
   --  A windowed program started from a menu has nowhere else to say it: on
   --  Windows and macOS its standard error goes nowhere.
   --
   --  Each host has its own place for this, apart from data and cache:
   --  $XDG_STATE_HOME (else ~/.local/state) on Linux, which the base directory
   --  specification names for logs; ~/Library/Logs on macOS, where Console.app
   --  lists them; %LOCALAPPDATA% on Windows, not the roaming %APPDATA%, since
   --  one machine's errors are no use copied to another.
   --
   --  @return The directory, or "" where the host will not say.
   function Log_Directory return String;

   function Temp_Directory return String;

   --  Create a private temporary directory under Temp_Directory.
   --
   --  Prefix is used as a readable filename prefix only; the returned path is
   --  host-chosen and should be treated as opaque by callers.
   --
   --  @return Full path to the created directory, or "" when none could be made.
   function Create_Temporary_Directory (Prefix : String) return String;

   --  Does the filesystem holding Path enforce DOS/Windows filename rules --
   --  case-insensitive, forbidding \ : < > " | ? *, the reserved device names
   --  and a trailing dot? True for a FAT, exFAT or NTFS volume, so a caller can
   --  refuse a name the destination cannot store even when the host itself is
   --  POSIX (a FAT USB stick on a Linux box).
   --
   --  Path is any path on the filesystem in question -- typically the directory
   --  a file is about to be created in. When the filesystem cannot be
   --  determined the answer follows the host: False on POSIX (do not invent a
   --  restriction), True on Windows (its volumes are DOS-family in practice), so
   --  an unknown case is never worse than validating by host alone.
   --
   --  Linux reads /proc/self/mountinfo (the table read at most once every
   --  Mount_Table_Lifetime, so a loop of name checks does not reread it), and
   --  for a "fuseblk" mount (ntfs-3g, exfat-fuse) udev's record of its device
   --  (Filesystem_Rules.Fuse_Block_Type);
   --  macOS asks the volume (statfs: msdos, exfat, ntfs); Windows answers
   --  True. Linux and macOS take Path through its links first, so a path
   --  under a link onto the stick is judged by the stick.
   function Uses_Dos_Filename_Rules (Path : String) return Boolean;

   --  How long Linux keeps the mount table it read for the filesystem
   --  questions here (Uses_Dos_Filename_Rules, Folds_Name_Case,
   --  Leaf_Name_Limit_At). A volume mounted or unmounted is seen at most this
   --  long after: mounts change seldom, while a search for a free name asks
   --  thousands of times in a row.
   Mount_Table_Lifetime : constant Duration := 2.0;

   --  How a filesystem measures the length of a leaf name.
   type Name_Length_Unit is
     (Bytes,
      --  The name's bytes as UTF-8 (ext4, btrfs, xfs, nfs).
      Utf16_Units
      --  The name's UTF-16 code units: a character beyond the Basic
      --  Multilingual Plane counts two (NTFS, FAT, exFAT, SMB, APFS, HFS+).
     );

   --  The longest leaf name a filesystem stores, and the unit it is counted
   --  in.
   type Leaf_Name_Limit is record
      Unit : Name_Length_Unit := Bytes;
      Most : Positive := 255;
   end record;

   --  How long a leaf name the filesystem holding Directory stores.
   --
   --  Linux: UTF-16 units for a DOS-ruled or SMB volume (255), bytes
   --  elsewhere, as many as the volume says (pathconf's _PC_NAME_MAX: 143 on
   --  an ecryptfs home) or 255 when it does not; macOS: 255 UTF-16 units on
   --  its own volumes (APFS, HFS+) and the DOS-family and SMB ones, 255 bytes
   --  on others (NFS); Windows: 255 UTF-16 units.
   --
   --  @param Directory A directory on the filesystem in question.
   --  @return The limit, (Bytes, 255) when nothing better is known.
   function Leaf_Name_Limit_At (Directory : String) return Leaf_Name_Limit;

   --  Path spelled as the host stores it, so one entry has one spelling
   --  however it was typed. Windows: a drive letter upper case, '/' read as
   --  '\', and each component after the root as the directory lists it --
   --  its stored case, its long name for an 8.3 short one (PROGRA~1) --
   --  without following a link or junction, which keeps its own name. A
   --  component that cannot be listed, and every one after it, stays as
   --  written. macOS: each component after "/" as its volume stores it
   --  (getattrlist's name, the entry itself, not followed), by the same
   --  rule (Path_Text.Posix_Stored_Form), so a folding volume's "/users/me"
   --  reads "/Users/me". Linux: Path as it is.
   --
   --  @param Path An absolute path.
   --  @return The stored spelling.
   function Stored_Spelling (Path : String) return String;

   --  Whether the filesystem holding Directory takes two names that differ
   --  only in letter case for the same file ("Notes.txt" and "notes.txt"),
   --  so a new name must not differ from an existing one by case alone.
   --
   --  Windows answers True; macOS asks the volume (pathconf's
   --  _PC_CASE_SENSITIVE: APFS and HFS+ fold case unless formatted not to)
   --  and answers True when it cannot tell; Linux answers True for a
   --  DOS-family volume or an SMB share (Filesystem_Rules.Folds_By_Type_Name)
   --  and False otherwise.
   --
   --  @param Directory A directory on the filesystem in question.
   --  @return True when names on it are compared without regard to case.
   function Folds_Name_Case (Directory : String) return Boolean;

end Hostkit.Fs;
