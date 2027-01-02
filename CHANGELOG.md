# Changelog

Notable changes to hostkit. Format follows [Keep a Changelog](https://keepachangelog.com/1.1.0/);
versioning follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Nothing has been released yet: every commit so far is `0.1.0-dev`, and the
consumers that depend on this crate do so by path pin. Until there is a tag,
**the commit is the version** — a release of a consumer has to record which
commit of hostkit it was verified against.

That is also why this file starts here rather than being reconstructed commit
by commit. What follows is what the crate offers and what changed in it
recently enough to matter to somebody pinning it; the history before that is in
`git log`, where each commit message says what the host actually did.

## [Unreleased]

### Added

- **`Hostkit.Secrets`: secrets kept in the system's keyring** -- the Secret Service on Linux (GNOME
  Keyring, KWallet) over sd-bus, the login Keychain on macOS, the Credential Manager on Windows -- by
  service and account: `Save`, `Find`, `Forget`, `Available`. A locked keyring is unlocked through its
  own prompt, waited for at most two minutes. The Linux test runs a private session bus and GNOME
  Keyring of its own, so the user's keyring is never touched.

- **`Hostkit.Regular_Files.Forget_Cached`: the host lets go of what it keeps of a file in memory**, so
  that the next read comes from the device: for a check of what was really written.

- **`Hostkit.Regular_Files.Open_In_Place`: an existing regular file opened for writing over what it
  holds**, refusing a link, a folder and a path that names nothing.

- **`Hostkit.Desktop_Background` and `Hostkit.Sharing`: a picture as the desktop's background, and
  files handed to the e-mail program or sent by Bluetooth.** SystemParametersInfoW and MAPISendMailW
  on Windows; elsewhere the desktop's own programs, whose command lines are in
  `Hostkit.Desktop_Commands`. Windows' Bluetooth wizard takes no files, so it is not offered there.
- `Fs.Templates_Directory` says where the files a new file may start as are: what the desktop
  calls that folder on Linux (`user-dirs.dirs`, read by `User_Folders`), the profile's on Windows,
  `~/Templates` on macOS.
- `Fs.Downloads_Directory` says where fetched files go: `XDG_DOWNLOAD_DIR` on Linux, the known
  folder FOLDERID_Downloads on Windows (wherever the user moved it), `~/Downloads` on macOS.
- `Spawn.Observe_Exit` no longer takes a stopped child for one that ended, which macOS reports
  though only ended ones are asked for.
- `Errors.Already_Exists` (EEXIST) is a cause of its own, so a caller whose exclusive create
  is refused knows the name was taken, though it is free again by the time it looks.
- `Process.Run_Captured (Empty_Environment => True)` starts a program by its path with no
  environment at all: through `/usr/bin/env -i` on POSIX, with an empty block on Windows,
  which has no such launcher.

- **`Hostkit.Held_Entries`: working inside a directory held open.** `Open` holds a file or
  directory without following a link and says which it is; `Open_In`, `Create_In`, `Move_In` and
  `Delete_In` name entries in the directory held, so a path swapped for a link meanwhile leads
  nowhere else. openat, linkat and unlinkat on Linux and macOS; on Windows a handle without
  FILE_SHARE_DELETE. `Directory_Listing.List` lists such a directory by its descriptor,
  `Private_Paths.Create_File` creates a file no other account can open at any moment, and
  `Directory_Write_Access.Grant_Tree` gives the directories of a tree about to be removed back
  to their owner.

- **`Hostkit.App_Tasks`: an icon for each task, and lines between the lists on KDE.** `App_Task`
  has an `Icon`, a name in the desktop's icon theme, written to the task's action on Linux.
  Where `XDG_CURRENT_DESKTOP` names KDE, `_SEPARATOR_` goes before each list, which its taskbar
  draws as a line; other desktops would show it as an action without a name and get none.

- **`Hostkit.Speech.Speak` takes a speed.** `Rate`, 50 to 200 % of the voice's own, is asked of
  spd-say as `-r` (-100 to 100), of say as `-r` in words a minute and of SAPI as `<rate absspeed>`
  markup; at 100 nothing is added. `Hostkit.Speech.Voices` maps it, so every host tests the mapping.

- **`Hostkit.Audio_Output`: sound out, with how much has been heard.** Interleaved signed
  16-bit samples at any rate from 8 to 192 kHz and up to 8 channels go to the default output,
  and `Played` says how many frames the listener has heard, so a picture can follow the sound.
  `Flush` drops what is queued and keeps the position (a pause); `Drain` waits for the end.
  Linux uses PulseAudio's simple library, opened by name (pipewire-pulse answers it), and counts
  heard frames as written less the server's latency; Windows uses winmm's waveOut and its
  position; macOS an AudioToolbox output queue, counting the buffers it hands back. Hosts
  without it refuse with a reason. Tested on Linux with PipeWire; the Windows and macOS bodies
  are compile-checked only.
- **`Hostkit.Printing`: printing pages as pictures, in process, on Windows.** Windows has no
  program a caller could hand a PDF to without a shell, so a job is a WINSPOOL device context
  made with the driver's own DEVMODE, copies and duplex set in it where the driver offers
  them; each page goes in as a 32-bit bitmap through StretchDIBits, scaled to fit the
  printable area and centred. `Printers` and `Default_Printer` come from EnumPrintersW and
  GetDefaultPrinterW. Linux and macOS print through CUPS's lp, which a caller starts with the
  PDF itself; libcups is not bound, so every call refuses there. Links winspool on Windows.
  The Windows body has been compiled for checking only; only Linux has run the test.

- **`Hostkit.Sound`: WAV files played in process on Windows.** Windows has no program that
  plays a sound file without a shell, so `Sound.Play` hands the file to winmm's PlaySoundW
  (asynchronous, never the default sound) and `Sound.Stop` ends it. Linux and macOS play
  through programs a caller starts, and their sound services are not bound: both refuse
  there. The Windows body has been compiled for checking only; only Linux has run the test.

- **`Hostkit.Speech`: speech on every host, in a voice of the text's language.**
  `Speak` takes a language and stops what was being spoken; `Speaking` says whether the
  text is still being spoken and `Failed` whether it could not be, so a caller can read a
  long text a sentence at a time. Windows hands the text to SAPI's SpVoice, escaped inside
  `<voice required="Language=...">` markup so the text cannot steer the voice; Linux runs
  `spd-say -w -l language`, and macOS `say -v` with the voice `say -v ?` lists for the
  language, each as a child with the text as an argument. `Hostkit.Speech.Voices` chooses
  the voice and builds the markup as text, tested on every host; `Use_Program` stands a
  program in for the speech program in tests. Windows CI has run only its purge call; the
  markup and the macOS voice choice have been compiled for checking only.

- **`Hostkit.Rich_Clipboard`: HTML and plain text on Linux's clipboard.** `Put` takes the X
  CLIPBOARD selection on a libxcb connection of its own, loaded when first needed, and a
  detached thread (not an Ada task, which would hold the program's end) serves text/html,
  UTF8_STRING and text/plain until another program takes it. libxcb rather than Xlib, whose
  default error handler ends the program on an X error. A Wayland desktop bridges it through
  XWayland. `Use_Selection` puts a private selection in CLIPBOARD's place for tests, which read
  it back on an X connection of their own; with no X display `Put` refuses as before.

- **`Hostkit.Image_Clipboard`: pictures on the clipboard, on every desktop host.** Windows
  has no program that puts a picture on the clipboard without a shell, so `Put` sets
  CF_DIB and the registered "PNG" format through user32. macOS puts the PNG on the general
  pasteboard as public.png (checked by the compiler only: no Mac has run it yet). Linux hands it
  to wl-copy under Wayland, else to xclip under X11, as image/png, without blocking and with
  SIGPIPE ignored while it writes, and gives up after five seconds on a copier that doesn't
  read. `Use_Program` stands a program in for the copier in tests, which cover a copier that
  reads it all, fails, is missing, stops reading or never reads, and a session with no display.

- **`Hostkit.Foreign_Allocations`: a say over the memory C allocates.**
  `Install` has the host's allocator ask a program's function before each
  allocation and fail it as out of memory when told no. On macOS every
  malloc zone registered at the first call has its allocating functions
  wrapped (malloc, calloc, valloc, realloc growth, memalign, and the options
  and typed variants of zone versions 15 and 16); frees are untouched. Around a
  fork the zones get their own functions back, and only the parent is
  wrapped again. Install checks that a large malloc comes to the wrappers,
  and is False when not; small blocks on Intel are not asked.
  `Refusal` says why. False elsewhere.
- **`Hostkit.Appearance`: the light or dark appearance the user chose.**
  `Preferred` reads GTK_THEME's dark variant, else gsettings' freedesktop
  `color-scheme` on Linux, `AppleInterfaceStyle` on macOS and
  `AppsUseLightTheme` on Windows; Unknown where the host cannot tell.
- **`Hostkit.System_Memory`: the machine's memory.** `Physical` reads how much there is, `Available`
  how much the host could hand out now without swapping: `/proc/meminfo` on Linux, `hw.memsize` and
  `host_statistics64` on macOS, `GlobalMemoryStatusEx` on Windows.

- **`Hostkit.Memory_Footprint`: the memory the process holds, as its host
  counts it.** `Current` reads every library's allocations together, C
  libraries and drivers included: resident memory on Linux
  (`/proc/self/statm`), the physical footprint on macOS (`TASK_VM_INFO`, which
  takes in GPU memory on Apple silicon), private committed bytes on Windows
  (`GetProcessMemoryInfo`); False elsewhere. It allocates nothing, so a
  program's own allocator can call it, as one keeping itself within a bound
  where `Memory_Ceiling` cannot. `Give_Back` has the C allocator return
  what it keeps of freed blocks, so the footprint shows what is in use.
- **`Hostkit.Memory_Ceiling`: a memory ceiling the host enforces.** `Lower`
  has the host refuse this process memory past a number of bytes, only ever
  lowering a ceiling a user or parent set; `Ceiling` reads it back. Linux sets
  the soft data-size limit, which counts every private writable mapping since
  4.7. Windows puts the process in a job object with a process-memory limit,
  nested in any job it is already in, and lets the programs it starts break
  away silently. macOS answers False: it will not lower the data-size limit
  (setrlimit refuses it on Intel and Apple silicon), which the test's
  companion shows.
- **`Hostkit.Allocations.Usable_Size`: what malloc really gave a block**
  (malloc_usable_size, malloc_size, _msize), for a program that counts its own
  allocations and must take back on free what it added.
- **`Hostkit.Drag_Out`: dragging files out of a window into another program.**
  `Start` takes over a drag that left a GLFW window and carries the files'
  paths to the program under the pointer, which copies or moves them; it
  returns how the drag ended. Linux speaks the X11 drag protocol (XDND) on a
  connection of its own, with libX11 loaded only when a drag starts, so it
  also works under a Wayland desktop through XWayland. Windows runs OLE's
  drag loop (DoDragDrop) with the shell's data object for the files, as
  Explorer drags them. macOS starts AppKit's drag session with a file URL
  for each path, as Finder drags them; the receiver moves or copies by
  Finder's rules (Option copies, Command moves).

- **`Hostkit.Fs.Own_Program`**: what to start to run this very program again.
  It is `Own_Executable`, except on Linux once the file the process was
  started from is removed or replaced: then the program still running, so a
  program that starts itself as a helper works through a rebuild or upgrade.

### Fixed

- On Windows, `Regular_Files.Create_New` refuses a name whose file is still being removed as
  a taken one (EEXIST), not as an access denied, so a caller goes on to the next name.
- On Windows a private entry, and what a private folder holds, reads as its owner's
  (`File_Permission_Bits`): its one access entry is for OWNER RIGHTS, which was taken for nobody,
  so the mode read 0, and given to another file locked that file's owner out.

- **A file made private by an elevated Windows process opens again.** `Private_Paths` gives such a
  file to its user, and the change of owner left the access entry inherit-only, so that nobody
  could read, rename or write it. The access list is now given once more after the owner.
  A folder such a process made can be made private as well: Windows refuses to reopen a folder by its handle, so it is
  opened by its path, and held to be the same one.

- **A shared hostkit links on Windows and macOS.** The system libraries were named only for the
  program that links a static hostkit, so building the library with
  `HOSTKIT_LIBRARY_TYPE=relocatable` failed there with undefined references. CI now builds the
  shared library on every host.

- **Windows: a file held open for reading can be replaced.** `Descriptors.Open_File`
  opened read handles without `FILE_SHARE_DELETE`, so an atomic write that ends with
  `Fs.Replace_File` over a file some reader held failed with a sharing violation, as
  POSIX hosts never do. Read opens now share delete as well, and `Fs.Replace_File`
  first renames with Windows 10's POSIX semantics (`SetFileInformationByHandle`,
  `FileRenameInfoEx`), since `MoveFileEx` still refuses to rename over a file that is
  open, shared or not; `MoveFileEx` stays the fallback where that rename is refused.
  The new test replaces a held file on every host; Windows CI failed it with sharing
  delete alone.

- **Windows permission bits no longer ask the domain controller.**
  `File_Permission_Bits` (and so `File_Mode_And_Ownership`) read the owner,
  group and Everyone triplets from the ACL alone. They asked
  `GetEffectiveRightsFromAcl` first, which looks up the members of every
  group an ACE names: on a machine in a domain that reached the domain
  controller, about a second per call and three calls per entry, so a
  folder of a hundred entries took minutes to list.

### Added

- `Hostkit.Mounts.Network_Share`: the share a Windows drive letter is
  mapped to, read from the local connection list without asking the network.

- **`Hostkit.Shell_Icons.Icon_Of`**: the icon the host's shell shows for a file, as straight-alpha RGBA rows from
  the top. On Windows the shell's `IShellItemImageFactory` gives it (a Start Menu shortcut's program icon, at the
  size asked, up to 256), on macOS `NSWorkspace`'s `iconForFile:` drawn into a bitmap of that size (AppKit and
  CoreGraphics opened by name at the first call); elsewhere `Supported` is False and no icon comes back. Windows
  now also links gdi32 and user32.

- **`Hostkit.Mounts.Is_Network_Path`**: whether a path is on a network
  drive or share, decided without asking the network -- a UNC path, or on
  Windows a drive letter mapped to a share (GetDriveType). A caller lists
  such a place without looking at it: a disconnected share answers only
  after Windows has tried to reconnect, tens of seconds each.

- **`Hostkit.Fs.Log_Directory`**: where this host keeps per-user logs --
  `$XDG_STATE_HOME` (else `~/.local/state`) on Linux, `~/Library/Logs` on
  macOS, `%LOCALAPPDATA%` on Windows; "" where the host will not say. A
  windowed program has nowhere else to report: on Windows and macOS its
  standard error goes nowhere.

- **`Hostkit.Spawn.Observe_Exit`**: whether a child has terminated, without
  collecting it -- waitid with WNOWAIT on Linux and macOS (the process id stays
  reserved until `Wait`), a zero-timeout wait on the process handle on Windows
  (handle and Job Object untouched). A caller can end what the child's group
  left running before `Wait` reaps the leader. Stops and continuations are not
  termination.

- **`Hostkit.Console.Attach_To_Parent_Console`**: a windowed program linked
  for Windows' GUI subsystem (`-mwindows`) gets no console window, and so no
  flash of one, when started from Explorer or the Start menu -- but its
  standard streams have no handle. Called first thing, this connects each
  missing standard output and error to the parent's console (AttachConsole,
  then CONOUT$), so --help and errors reach the shell it was run from, or to
  NUL when there is none; missing standard input goes to NUL. Streams
  redirected to a file or pipe are left alone. Nothing on Linux and macOS.

- **`Hostkit.Mounts.Is_Network (Filesystem_Type, Mount_Point)`** and
  **`Hostkit.Mounts.Filesystem_Root`**: whether a mount reaches across the
  network by its type or a UNC mount point, and the path naming the whole
  filesystem tree ("/" on Linux and macOS, none on Windows, where "/" is
  drive-relative), so a consumer listing roots stops testing `Host.Current`
  and UNC prefixes itself.

- **`Hostkit.Filesystem_Rules.Is_Dos_Device_Name`**: whether DOS reserves a
  last path component for a device (CON, PRN, AUX, NUL, CONIN$, CONOUT$, COM
  and LPT with 0 to 9 or a superscript one, two or three), as one pure rule a
  consumer validating names shares with hostkit.

- **`Hostkit.Lease_Files.Held_File_Removable`**, **`Hostkit.Metadata.Inherit_Rewrites_Change_Times`**
  and **`Hostkit.Trash.Has_Volume_Trash_Folders`**: what a held lease, inherited
  access and per-volume trash folders do on this host, answered by the body the
  build chose, so a consumer stops checking `Host.Current` for them. Windows
  refuses to remove a held file, rewrites change times when access is
  inherited, and keeps its volumes' Recycle Bin to the shell; Linux and macOS do
  the opposite; a host without a body refuses all three.

- **`Hostkit.Host.Configured_Format_Locale`**: the locale the desktop has
  been configured to format dates (`Time_Formats`) or numbers
  (`Number_Formats`) in. Linux reads KDE Plasma's `~/.config/plasma-localerc`
  (`[Formats]`), then `/etc/locale.conf` and `/etc/default/locale`, the
  category's own key before `LANG`, quotes taken off, files over 256 KiB
  ignored; Windows and macOS keep formats in the regional setting
  `Native_Locale` reads and answer `""`. Moved here from files.
- **`Hostkit.Fs.Canonical_Path`**: a path's canonical form only when all of
  it is there -- "" for a missing part, a dangling link or a loop of links,
  the same answer on every host. `Real_Path` keeps its Windows answers for
  those (a missing leaf joined to its resolved folder, a dangling link
  followed by its text, a loop's smallest member), which callers comparing
  roots rely on; the spec now says so.
- **`Hostkit.Trash.Move_To_Trash (Path, Trashed_Path)`**: says where the item
  went -- the Recycle Bin's `$R` path on Windows, and on macOS the path the
  Finder gave it (`resultingItemURL`), so a caller can put it back.
- **`Hostkit.Windows_Errors.After_Refused_Replace`**: the pure decision behind
  Windows `Replace_File`'s retries, tested on every host.
- **`Hostkit.Fs.Leaf_Name_Limit_At`**: how long a leaf name the filesystem
  holding a directory stores, and in what unit (`Name_Length_Unit`: bytes,
  or UTF-16 units on NTFS, FAT, exFAT, SMB, APFS and HFS+). Linux asks the
  volume (`_PC_NAME_MAX`: 143 on ecryptfs); macOS counts UTF-16 units, so a
  name of 100 CJK characters is not refused there as 300 bytes.
- **`Hostkit.Fs.Stored_Spelling`** and the pure
  **`Hostkit.Windows_Paths.Stored_Form`**: a Windows path in the spelling the
  volume stores (drive letter, separators, stored case, long names for 8.3
  ones, without following a junction). macOS spells each component as its
  volume stores it (`getattrlist`'s name, not followed), by the pure
  **`Hostkit.Path_Text.Posix_Stored_Form`**; Linux paths come back as they
  are.
- **`Hostkit.Filesystem_Rules.Fuse_Block_Type`** and **`Device_For_Mount`**:
  a `fuseblk` mount (ntfs-3g, exfat-fuse) is named by its subtype or by
  udev's record of its device (`/run/udev/data/b<major>:<minor>`,
  `ID_FS_TYPE`), so an NTFS stick on Linux gets Windows naming rules and
  UTF-16 name lengths; an unidentified one keeps POSIX rules.
- **`Hostkit.Filesystem_Rules.Folds_By_Type_Name`**,
  **`Utf16_By_Type_Name`** and **`Decode_Mount_Field`** (the mount table's
  `\ooo` escapes, shared with `Hostkit.Mounts.Table`).
- **`Hostkit.Lease_Files.Truncate`**: cut a held lease back to a shorter
  length, durably, as `Write_At` makes its bytes durable -- how a record a
  failed `Write_At` left half-written (a full disk) is taken back off the end,
  so the next record is not appended after a torn one.
- **`Hostkit.Desktop_Entries.Locale_Variable`**: which variable decides a
  locale category -- the first of LC_ALL, the category's own and LANG that
  is set -- the one reading of POSIX's precedence. `Message_Locale` is its
  value for LC_MESSAGES; a consumer reading LC_TIME or LC_NUMERIC asks the
  same function instead of spelling the order again.
- **`Hostkit.Fs.Entry_Is_Absent`**: whether nothing at all is at a path
  (no entry, no link in its place), told apart from the host not saying.
  `Kind_Of` and `Is_Link` answer `Missing_Entry` and `False` for both, so a
  caller that took "gone" as done (a removal it need not retry) took a
  refused lookup -- EACCES on a folder on the way, EIO -- for success. POSIX
  asks lstat (statx without following on Linux), Windows
  GetFileAttributesExW of the long form; a refusal raises
  `Ada.Directories.Use_Error`.
- **`Hostkit.Desktop_Entries.Message_Locale`**: the first of LC_ALL,
  LC_MESSAGES and LANG that is set, trimmed and otherwise as written -- the
  reading `Message_Locale_Candidates` makes, now public so a consumer's
  interface catalogs follow the same variables in the same order as the
  localized keys (files had its own copy).

- **`Hostkit.Desktop_Entries`**: the one reading of freedesktop Desktop
  Entry files, which files (Open With) and launcher each had a copy of --
  and the copies disagreed: launcher passed an unknown string escape on to
  the program and took a second file code, where files refused the entry.
  Strict, as files read them: malformed lines and group headers, duplicate
  keys and groups, invalid booleans and escapes, and a localized value
  without its base key make a file no entry; Name, Icon and Comment take
  the best value for the locales given (`Locale_Candidates`,
  `Message_Locale_Candidates`); OnlyShowIn and NotShowIn are decoded lists
  checked against every current desktop (`Shown_In`); TryExec must be
  runnable; Exec is split by its own quoting rules (`Split_Exec`) and its
  field codes expanded for a launch on some targets (`Expand_Field_Codes`,
  `Command_For`, `Takes_One_Target`), %i %c %k included; Terminal, Path and
  MimeType are read. `Scan` walks "applications" folders
  (`Application_Folders`, from `Fs.Application_Data_Directories`) by
  desktop-file id in precedence order -- a hidden entry masks a later
  folder's -- reading linked entries but never descending into a linked
  folder, with every file, line, list and walk bounded. The same on every
  host: a format, here by exception so that every program that starts
  what the desktop lists reads it the same way.
- **`Process.Shell_Start_Target`**, and `Has_Shell_Start_Shape` with the
  file: the Windows opener's shape (`cmd /c start "" <file>`) and the file
  it opens, so a caller opening that file with `Open_Native` no longer
  needs to know the shape's argument positions.
- **`Process.Terminal_Program_Prefix`**: the one table of the arguments
  that hand a program to a terminal -- `-e` for xterm's family (and tilix,
  terminology), `-x` for xfce4-terminal and terminator, `--` for
  gnome-terminal, kgx, ptyxis and foot, `start --` for wezterm, nothing for
  kitty and Windows Terminal, `/k` for cmd -- and False for PowerShell,
  macOS's `open` and the shells (an unlisted terminal: `-e` on POSIX, see
  Changed). Matched by program name (no folder,
  no `.exe`, any case), so every program running a desktop entry's
  `Terminal=true` agrees on it; launcher's own copy lacked kitty and tilix.
- **Windows names that are not UTF-16 list, and round-trip.** NTFS keeps an
  unpaired surrogate in a name; every UTF-16 to UTF-8 conversion in the
  Windows bodies raised on one, so a single such name left a whole folder
  unlistable. `Windows_Paths.To_UTF_8` and `From_UTF_8` carry it as WTF-8
  (the lone surrogate as its own three bytes, `ED A0..BF xx`), which a
  caller sees as invalid UTF-8 just as it sees a POSIX name that is not
  text, and which goes back to Windows as the same unit; well-formed text
  converts as before, except that a leading U+FEFF is kept as part of a
  name. A recycled item's `$I` path is read the same way rather than
  refused. `Windows_Paths.Native` also makes a long relative or dotted path
  absolute (`Native_Form`, after `Path_Text.Absolute`) so it takes the
  `\\?\` prefix too.
- **`Fs.Font_Directories`**: where the host keeps fonts, the system's
  folders before the user's -- on Windows the Fonts known folder (wherever
  Windows is installed) and the per-user `%LOCALAPPDATA%\Microsoft\Windows\Fonts`.
- **`Metadata.Set_Exact_Permissions`**: the old Windows `Set_Permissions`
  (a protected DACL of exactly the three accounts' bits), for a caller --
  a test fixture -- that needs access taken away even from an
  administrator; `chmod` on POSIX.
- **A permission update's whole access record.** On Windows
  `Update_Entry_Metadata` reports the DACL before and after a permission
  update as SDDL (`Previous_Access`, `Applied_Access`), and with
  `Access_Text` puts such a record back exactly: how an undo restores what
  an edit changed. Empty, and ignored, on POSIX.

- **Copies keep Windows' named streams, encryption, and take their new
  folder's access.** `Metadata_Copy.Capture` lists an entry's named data
  streams and `Apply` copies them -- the Zone.Identifier (Mark of the Web)
  a browser puts on a download among them -- before the times and the
  read-only attribute; a volume without streams (FAT, exFAT) takes the
  entry without them, as with xattrs. `Metadata_Copy.Is_Encrypted` and
  `Regular_Files.Create_New`'s new `Encrypted` make a copy of an EFS file
  encrypted from its creation (refused, never decrypted, where the volume
  cannot), and `Apply` marks a copied encrypted directory.
  `Metadata.Inherit_From_Parent` gives an entry renamed out of a private
  stage the access its new parent hands down (POSIX: nothing to do).
- **Why a Windows call failed, through errno.** Hostkit's Windows bodies call
  Win32 directly, which reports through `GetLastError` and leaves errno
  alone, so a caller telling a full disk from a refusal by errno saw nothing.
  `Errors.Set_Errno_From_Last_Error` (a no-op on POSIX) now puts the reason
  there after each failing call a caller reports -- creating, deleting,
  renaming and linking in `Fs`, `Metadata`, `Metadata_Copy`,
  `Regular_Files`, `Durability`, `Private_Paths`, `Lease_Files` and
  `Directory_Listing` -- through the pure table `Windows_Errors.Errno_Of`
  (access denied is EACCES, a sharing or lock violation EBUSY, a full disk
  ENOSPC, write protection EROFS, a name too long ENAMETOOLONG), tested on
  every host.
- `Fs.Kind_Of` reads a Windows device (`NUL`, `CON`, a `\\.\` name) as
  `Special_File_Entry`, as POSIX reads `/dev/null`.
- `Fs.Delete_Tree_No_Follow` on Windows deletes an entry whose own DACL
  refuses reading (mode 0) where its folder grants the delete, as a POSIX
  folder's write bit lets an unreadable file go.

- **File operations past Windows' 260-character path limit**, with one
  contract on every host. GNAT's Windows runtime refuses a longer path in
  `Ada.Directories`, `GNAT.OS_Lib` and `Stream_IO`/`Text_IO` (`Name_Error`
  "file name too long") before Windows is asked; these ask Windows through
  the `\\?\` form and POSIX directly:
  - `Fs.Create_Directory` (mkdir with the creation mask; `CreateDirectoryW`)
    and `Fs.Create_Path` (each missing ancestor, read from the text), neither
    replacing anything;
  - `Fs.Delete_File`: a file, or a link itself (unlink; `DeleteFileW`, a
    read-only file's attribute cleared first, a directory link removed as
    `Delete_Link` removes one);
  - `Regular_Files.Create_New (Path, Mode)`: `O_CREAT|O_EXCL|O_WRONLY` as
    `GNAT.OS_Lib.Create_New_File`, but close-on-exec, with the caller's mode,
    and `_wopen` of the long form on Windows -- a C runtime descriptor for
    `GNAT.OS_Lib.Write`, `Skip_Zeros`/`Finish_Sparse` and
    `Durability.Sync_Descriptor`;
  - `Fs.Open_Stream`/`Fs.Create_Stream` and `Fs.Open_Text`/`Fs.Create_Text`:
    the host opens the file (fopen; `_wfopen` of the long form) and GNAT's
    `Stream_IO.C_Streams`/`Text_IO.C_Streams` wrap it, which record the name
    without checking it -- `Name` answers "" past GNAT's limit;
  - `Fs.Current_Directory`, of any length (getcwd allocating;
    `GetCurrentDirectoryW` asked for its length);
  - `Fs.Size_Of` and `Fs.Modification_Time_Of (Path, Follow_Links)`: what
    `Ada.Directories.Size` and `Modification_Time` answer, `Name_Error` when
    nothing (or no file, or for a time no file or folder) is there and
    `Use_Error` when the host will not say -- statx; stat/lstat by the
    `Darwin_Symbols` names; `GetFileAttributesExW`, a link to be followed
    opened as its target and asked with `GetFileInformationByHandle`. The time
    is the host's UTC instant (st_mtime with nanoseconds, FILETIME) counted
    from an epoch made with `Time_Zone => 0`, never local time. Consumers
    no longer need to know that `Metadata.Entry_Revision.Modified_Seconds`
    holds a raw FILETIME on Windows;
  - `Fs.Is_Owner_Readable`/`Fs.Is_Owner_Writable`: what
    `GNAT.OS_Lib.Is_Owner_Readable_File`/`Is_Owner_Writable_File` answer --
    the owner's mode bit of a stat on POSIX, as GNAT reads it (not
    access(2)); on Windows, as GNAT does, the file's security descriptor
    (`GetSecurityInfo` on a handle of the long form) checked with
    `AccessCheck` against an impersonation copy of this process's token
    (`DuplicateToken`), writing refused for a read-only entry, and on a
    network volume (`GetVolumePathNameW`, `GetDriveTypeW`) the attributes
    alone. GNAT's own answer False past 260 characters.
- `Path_Text.Absolute (Path, Base)`: a path made absolute against a base and
  its "." and ".." resolved from the text alone -- separators kept, no link
  followed, Windows root-relative (`\dir`) and drive-relative (`C:dir`) paths
  read the Windows way on any host, the `\\?\` form left as Windows reads it.
  `GNAT.OS_Lib.Normalize_Pathname` follows links by default and refuses a
  long path on Windows.

- `Path_Text.Root_Length`, `Path_Text.Leaf` and `Path_Text.Parent`: a path's
  root, last component and parent read from its text alone, with Windows and
  POSIX semantics on every host -- drives, `\\server\share`, the `\\?\` and
  `\\?\UNC\` forms -- and no limit on a component's length, where GNAT's
  Windows `Ada.Directories` refuses one past 256 characters and reads
  `\\server\share` as a folder of `\\server`.
- `Fs.Kind_Of (Path)`: what a path names, as `Ada.Directories.Kind` says it,
  asked on Windows through the `\\?\` form so a path past 260 characters
  still answers.
- `Fs.Folds_Name_Case (Directory)`: whether a volume takes names differing
  only in case for one file -- Windows yes, macOS asks the volume
  (`pathconf _PC_CASE_SENSITIVE`), Linux yes for a DOS-family volume.

- `Process.Default_Terminal` and `Process.Terminal_Command`, moved from
  files: TERMINAL, else the host's usual terminals; and the command line
  that opens one in a folder (Windows Terminal's `-d`, macOS's
  `open -a Terminal`).

- `Environment.Set` and `Environment.Clear`, taking UTF-8: on Windows through
  `SetEnvironmentVariableW`, so a non-ASCII value set in-process reads back
  unchanged (`Ada.Environment_Variables` passed it on in the ANSI code page).

- `Microphone` on Windows (winmm's waveIn, `-lwinmm` linked) and macOS
  (AudioToolbox's input queue, opened by name); there a Read gives up after
  three seconds of nothing. `Source_Present ("")` asks for the
  default.

- `Microphone.Source_Present` (Present, Absent, Unknown): whether the sound
  server has a source of a name, through libpulse's introspection opened by
  name; `Open` refuses a source the server does not have, or cannot be asked
  about, where PipeWire's pulse server would have recorded the default
  instead.

- `Microphone` (Open, Read, Close, Is_Supported): one channel of 16-bit
  samples at 16 kHz from the default or a named source. Linux records through
  libpulse-simple, opened by name, which pipewire-pulse also answers; macOS
  and Windows answer Unsupported until they are done. For model_runner's
  speech input.

- `Mounts` (Table, Find, Removable): the mount table (Linux's /proc/mounts,
  escapes decoded; empty where a host keeps none) and whether a block device
  is on a removable disk (/sys/block), moved from files.

- `Process.Default_Opener`: the command line that opens a file in the host's
  default application (cmd /c start, open, or an xdg-mime/gio script), with
  a caller's token for the file, moved from files.

- `Regular_Files` (Open_Read, Skip_Zeros, Finish_Sparse) and
  `Directory_Write_Access` (Prepare, Finish, Release), moved from files, which
  bound open/statx/fstat/fchmod/lseek/ftruncate and CreateFileW itself in
  per-OS bodies of its own. Behaviour unchanged.

- `Metadata.Account_Id` (mod 2**32) for user and group ids, with
  `Account_Image`, `Parse_Account_Id` and `Fits_Natural`. `File_Ownership`,
  `File_Mode_And_Ownership`, `Set_Ownership`, `User_Id_For_Name`,
  `Group_Id_For_Name`, `User_Name_For_Id` and `Group_Name_For_Id` take and
  give it; their Natural forms remain as overloads for existing callers. A
  call with an integer literal for the id (`User_Name_For_Id (0)`) is now
  ambiguous and needs `Account_Id'(0)`.

- `Linux_Abi`: the statx record and the machine-dependent O_NOFOLLOW and
  O_DIRECTORY values, shared by the Linux bodies instead of copied into each.

- `Metadata.Change_Stamp` on macOS (stat: modification and change times to
  the nanosecond, size, inode) and Windows (FILE_BASIC_INFO's LastWriteTime and
  ChangeTime as Unix seconds and nanoseconds, size, file index), in Linux's
  words; both said `Available => False` before, so their callers could only
  trust size and modification time, which an unpacker or a script sets back.

- `Fs.Read_Beneath`: read an ordinary file at a path below a root without
  following a symbolic link or reparse point anywhere on the way, the check
  being the open itself. POSIX walks from a descriptor of the root with openat
  and O_NOFOLLOW; Windows opens each part as itself, refuses a reparse point and
  holds each directory without FILE_SHARE_DELETE until the read is done. A
  check-then-read (Real_Path, then open) leaked the outside file 7-42 times in
  20,000 swaps of a directory for a link; this leaked none. `Read_Unsupported`
  on an unknown host.

- `Durability.Reserve_Space`: a file given its blocks up front (posix_fallocate
  on Linux), so a file written through a shared mapping is refused before it is
  written rather than faulting its writer when the disk fills; `Not_Supported`
  on macOS, Windows and unknown hosts.

- `Process.Run_Captured (Clean_Wrapper => True)`: with `Whole_Group`, on Linux,
  the shell that stands for the group starts with no environment but `PATH`, so
  a caller that passes its program only what it may have (`env -i`) leaves
  nothing else readable in `/proc/<parent>/environ`. Ignored on other hosts.

### Changed

- **Detached-child housekeeping no longer creates a library-level task.**
  `Hostkit.Process` records only children it launched and performs the same
  nonblocking reap directly after launch. Merely importing process helpers no
  longer creates a task or adds GNAT's fixed task-finalization delay. The new
  `hostkit_source.gpr` lets small tools bind only their actual Hostkit closure.

- **One spawn and one pseudo-terminal body for Linux and macOS.** The two
  copies of each differed only in ABI numbers (WCONTINUED, SIG_SETMASK, ELOOP,
  ENAMETOOLONG, TIOCSCTTY, O_NOCTTY), how a resumed child's wait status is
  encoded, how the environment pointer is reached (`environ` against
  `_NSGetEnviron`) and whether a write to an unheld pseudo-terminal fails.
  Those now live in each host's `Hostkit.Posix_Abi`, and `src/platform/posix`
  holds the one body of each; ioctl, open and fcntl are bound variadic
  (`C_Variadic_2`) for both, as Apple silicon needs.

- **One token reader on Windows, one privacy rule on Linux and macOS.** The
  process-token read (`Read_Token`, `Token_Buffer`, the TokenUser and
  TokenOwner classes) and the user's SID text (`Current_User_Sid_Text`) live
  once in `Hostkit.Win32`, where three drifted copies served the trash,
  `Private_Paths` and `Private_To_Current_User`. The owner, mode and link rule
  of `Private_To_Current_User` is written once in `src/platform/posix`
  (`Hostkit.Metadata.Private_By_Mode`); macOS adds only its extended-ACL test.

- **Windows `Replace_File` replaces a read-only target**, as POSIX rename
  does: the attribute is cleared once and the move tried again at once (put
  back if it still fails), instead of a second of retries that all fail.
- **macOS metadata copies keep the entry's flags and extended ACL**: the
  Finder's hidden flag, no-dump, immutable and append-only (applied last), and
  the ACL `listxattr` does not show (`acl_get_link_np`/`acl_set_link_np`),
  best effort as xattrs.
- **Linux and macOS share one `Hostkit.Fs` body for 42 subprograms**
  (`src/platform/posix/hostkit-fs-*.adb` subunits): what differed was only the
  stat call, errno numbers, the no-replace rename and the link call, now
  small per-host hooks. Behaviour is unchanged.
- Linux decides a volume's naming rules from mount points with their
  escapes decoded: a FAT stick labelled "NO NAME" (`NO\040NAME` in
  mountinfo) gets DOS rules. SMB shares (`cifs`, `smb3`) fold case. The mount
  table is read at most once every `Mount_Table_Lifetime` (2 s), not once a
  question, and a path is taken through its links first.
- macOS `Uses_Dos_Filename_Rules` asks the volume (statfs `f_fstypename`:
  msdos, exfat, ntfs) instead of always answering False. The statfs layout
  moved to `Hostkit.Darwin_Abi`, shared by the macOS bodies.
- **`Process.Terminal_Program_Prefix` falls back to `-e` on POSIX.** st,
  lxterminal and qterminal take `-e`; mate-terminal and sakura take `-x`.
  A terminal not listed is handed `-e` on Linux and macOS, as consumers did
  before the table existed, instead of being refused; PowerShell, `open` and
  the command-line shells (sh, bash, zsh, fish, ...) are still refused, and
  so is an unlisted terminal on Windows.
- **POSIX shell commands run under `/bin/sh`, not `$SHELL`.**
  `Shell.Executable` -- what `Process.Run_Shell_Command` runs -- is
  `/bin/sh` on POSIX: commands are quoted for sh, and fish, nushell and tcsh
  read a quoted backslash or a spliced quote their own way. The user's own
  shell, for opening an interactive one, is the new
  `Shell.Interactive_Executable`. The spec's COMSPEC wording now says what
  the body does (the build's host decides, never the environment).

 from `src/platform/posix`
  (clock, command line, environment, signals) and one errno binding
  (private `Hostkit.Posix`); what differs between the two -- the errno
  symbol and the signal numbers -- is in each host's private
  `Hostkit.Posix_Abi`. The Windows bodies take `WIN32_FIND_DATAW`,
  `WIN32_FILE_ATTRIBUTE_DATA`, `FindFirstFileW`/`FindNextFileW`,
  `GetFileAttributesExW` and the link reparse tags from `Hostkit.Win32`
  rather than each declaring its own. No behaviour changes.
- **A Windows permission edit is an edit.** `Metadata.Set_Permissions` and a
  permission `Update_Entry_Metadata` used to replace the DACL with three
  protected ACEs, dropping SYSTEM's, the Administrators' and every inherited
  ACE. They now replace only the explicit ACEs of the owner, the primary
  group and Everyone whose bits change, keep every other ACE and the DACL's
  inheritance, deny the owner a right that inheritance or a group would
  still give it, and change the entry alone. Consumers that used
  `Set_Permissions` to lock something away on Windows want
  `Set_Exact_Permissions`.
- **A whole group ends with its leader on Windows.** `Run_Captured` with
  `Whole_Group` now creates its job with `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`:
  what the program left running ends when it does, and when the caller dies,
  as on Linux.

- **`Fs.Delete_Tree_No_Follow` stays on its own mount (POSIX).** An entry
  on another mount than its folder is refused with `EXDEV`, the tree's own
  root included, rather than emptied: a filesystem mounted inside a tree is
  no longer deleted with it. On Linux 5.8 and later statx's mount ids say
  which mount, so a bind mount of the same device is caught while a btrfs
  subvolume or an overlayfs file with its lower layer's device is not
  mistaken for one; before that, and on macOS, another device is another
  mount.
- **`Fs.Delete_Empty_Directory` refuses a link to a folder on Windows** with
  `ENOTDIR`, as `rmdir` does; `RemoveDirectoryW` used to remove a directory
  symbolic link or junction. `Delete_Link` removes a link.
- **ELOOP for a refused link on Windows.** `Windows_Errors.Errno_Of` reads
  `ERROR_STOPPED_ON_SYMLINK` as `ELOOP` (114 in the UCRT), not `EINVAL`, so a
  link `Update_Entry_Metadata` or `Regular_Files.Open_Read` refuses says so
  as on POSIX.
- **An entry identity no longer needs a birth time (Linux).**
  `Metadata.Entry_Identity_Of` and `Update_Entry_Metadata` required
  `STATX_BTIME`, so on a filesystem that keeps none (ext2/3, older tmpfs,
  many network filesystems) no identity was available and every bound
  update was refused. The generation is zero there, on every read alike.
  macOS reads a placeholder (negative) birth time modulo 2**64 rather than
  giving up on the identity.

### Fixed

- **Windows `Fs.Kind_Of` device check** now also takes COM0, LPT0 and the
  superscript-digit ports (COM¹ ...), which Windows reserves too: it matched
  only 1 to 9. It asks `Filesystem_Rules.Is_Dos_Device_Name`.

- **Windows children inherit only their own handles.** `Spawn.Start` and
  `Native.Run_Captured` called CreateProcessW with bInheritHandles TRUE and no
  list, so a child started while another task was starting its own took that
  one's pipe ends and capture files too: the other reader waited for an end of
  file that never came, and its capture file stayed locked. Every child now
  gets a STARTUPINFOEXW whose PROC_THREAD_ATTRIBUTE_HANDLE_LIST names exactly
  its standard handles (inheritable ones, deduplicated; this process's own
  where nothing is redirected), and bInheritHandles is TRUE only when that
  list is not empty. `Run_Captured`'s files are created non-inheritable and
  marked so only just before the child starts. The list is freed on every
  path (`Hostkit.Win32.Child_Attributes`).
- **POSIX account lookups are safe from several tasks.** `Metadata`'s
  name/id lookups, `Fs.Home_Directory`/`Home_Directory_Of` and
  `Native.User_Group_Ids` used getpwnam/getpwuid/getgrnam/getgrgid, whose
  one static buffer a lookup on another task overwrites. They now go through
  one shared `Hostkit.Posix.Accounts` over the `_r` forms with a buffer of
  their own (sized from sysconf, grown on ERANGE to 4 MiB), with each host's
  own `struct passwd` (`Hostkit.Posix_Abi`).
- **macOS volume capacity saturates.** `Volume_Capacity_Of` multiplied block
  counts unchecked and converted u64 inode counts directly, so a FUSE or
  network volume answering UINT64_MAX raised, and the handler dropped the
  read-only flag and name limit with the byte counts. Linux's saturating
  helpers moved to `Hostkit.Posix` and both hosts use them.
- **A lease file is never visible unlocked.** `Lease_Files.Create` on Linux
  and macOS opened the final name with O_EXCL and only then locked it; in
  between, another process's scavenger could lock it, find what it guards
  absent and delete it. The lease is now made under a unique temporary name
  in the same folder, locked, and then given its name with a no-replace
  rename (link and unlink where the filesystem has none); a taken name is
  still `Refused`, and a failure removes the temporary. Windows already
  excluded writers and deleters through the share mode of its CreateFileW.

- **Windows `Delete_Link` removes a read-only link.** A link with the
  read-only attribute (`attrib +R /L`) was refused with ERROR_ACCESS_DENIED,
  retried for about 60 ms and failed, where POSIX unlink takes it. The link's
  own attribute is now cleared first and put back only when the removal fails
  in the end, as `Delete_File` and `Delete_Empty_Directory` do.
- **Windows stream opens no longer retry on a stale error.** `_wfopen` can
  refuse without a Win32 call (EINVAL, EMFILE), which left GetLastError
  holding an earlier call's code; a stale sharing violation made the open
  retry for about 3.3 s. The last error is now cleared before each attempt
  and read before errno, and only a fresh hold or refusal is retried.

- **A directory read that fails part-way fails the listing on Linux and
  macOS.** `Directory_Listing.List` took readdir's NULL for the end of the
  directory without asking errno, so EIO on a failing disk or ESTALE on a
  lost share returned a shorter listing as a whole one -- and a copy
  succeeded with entries missing. Windows already failed it. One
  errno-checked loop (`Hostkit.Posix.Read_Directory`) now serves both hosts.

- **Windows no longer answers "absent" for what it cannot reach.**
  ERROR_BAD_NETPATH and ERROR_BAD_NET_NAME are what a sleeping server or a
  dropped connection answers too, so `Entry_Is_Absent` and the other asks
  now raise Use_Error for them, and errno reads EHOSTUNREACH, not ENOENT.
  ERROR_CANT_RESOLVE_FILENAME (a link loop) is nothing there only past a
  final link followed, as ELOOP is on POSIX; met on the way it is Use_Error,
  as the spec said, and errno reads ELOOP.

- **Windows `Delete_Link` and `Delete_File` decide "link" by the reparse
  tag**, as `Is_Link` does. A OneDrive placeholder or a deduplicated file is
  a reparse point too: `Delete_Link` deleted one (the spec leaves a regular
  file alone), `Delete_File` removed an empty placeholder folder, and a
  read-only placeholder skipped the read-only clearing an ordinary file gets.

- **`Spawn.Group_New` owns a process tree on Windows.** The child is started
  suspended, assigned to a Job Object and then resumed; after its leader has
  ended, `Spawn.Release` terminates descendants still in that job. A shell,
  language server or other supervised helper can therefore leave no child
  behind merely because Windows has no POSIX process-group identifier.

- **cmd no longer expands `%NAME%` in a quoted argument.** cmd expands
  `%NAME%` on its command line inside double quotes too, and has no escape
  for `%` there, so `Shell.Quote` on Windows (now `Shell.Cmd_Quote`, with
  `Shell.Sh_Quote` beside it; both host-independent, so testable anywhere)
  refuses an argument holding `%`, a line break or a NUL: it returns "",
  `Shell.Command_Line` and `Process.Terminal_Command` return "" in turn, and
  `Run_Shell_Command` refuses an empty command. `Shell.Can_Quote` asks
  first. cmd is started `/V:OFF`, so delayed expansion cannot read `!NAME!`
  either. A caller with such an argument starts the program directly.
- **`Metadata.Keep_Id` leaves an id as it is.** `Set_Ownership` takes
  `Keep_Id` (and `Update_Entry_Metadata` `Keep_Id_Field`) for the user or
  the group: (uid_t) -1 / (gid_t) -1 to chown on POSIX, that half left out
  of the write on Windows. Keeping both asks the host for nothing at all,
  since a chown that changes nothing still clears set-user-id and
  set-group-id, and on Linux the file's capabilities -- now documented on
  `Set_Ownership`, `Update_Entry_Metadata` and `Fs.Set_Owner`.

- **A relative path read from a `\\?\` base has its dots resolved.**
  `Path_Text.Absolute ("..\x", "\\?\C:\dir")` returned
  `\\?\C:\dir\..\x`, which Win32 does not normalise in the long form and so
  read as a folder named `..`. The base's own components are still kept as
  written, but the relative part's `.` and `..` are resolved against them,
  the prefix and its root standing as the root (`\\?\C:\x`); a
  drive-relative `C:x` is read from a long-form base on that drive too.
- **`Process.Launch` no longer takes a spawned child's exit status (POSIX).**
  Its reaper -- and `Open_Native`'s -- collected with `waitpid` on any child,
  so a child that `Spawn` or `Run_Captured` was tracking could be collected
  first, and `Spawn.Wait` then said `Wait_Lost` (`Run_Captured`, exit -1).
  Launch and Open_Native now note the children they start, and the reaper
  collects only those, by process id. Mixing `Launch` with `Spawn` is safe.
- **`Spawn.Start` and `Spawn.Wait` ride out a signal (Linux, macOS).** A read
  of the exec-status pipe that a signal interrupted was taken for "the exec
  succeeded", and any other failed read too; it is now asked again on
  `EINTR`, and any other failure reports `Spawn_Failed` with the child
  stopped and collected. `Wait` and `Wait_Any` retry `waitpid` on `EINTR`
  rather than answering `Wait_Lost`. The child's working directory is made a
  C string before the fork, so nothing between fork and exec allocates.
- **A watch lets go of a deleted folder.** On every host a watch whose folder
  was deleted, moved away or unmounted stayed active, heard nothing more, and
  `Watch_Path` on the same path did nothing because it looked like a repeat.
  `Poll` now notices -- Linux by parsing the inotify records
  (`IN_DELETE_SELF`, `IN_MOVE_SELF`, `IN_UNMOUNT`, `IN_IGNORED`), macOS by
  `NOTE_DELETE`/`NOTE_RENAME`/`NOTE_REVOKE`, Windows by a handle that cannot
  be rearmed or a path that is no longer a folder after a change -- reports
  it as a change, and releases the watch, so `Is_Active` is False and the
  path can be watched again.
- **Windows: `Spawn.Start` with `Replace_Environment` and an empty
  `Environment` gives the child an empty environment**, as Linux and macOS
  do. It passed no block at all, which `CreateProcessW` reads as "inherit",
  so the child got the parent's whole environment.
- **A failed `Fs.Delete_Tree_No_Follow` keeps its errno (POSIX).** A folder
  the walk could not open was then asked for its statx through the -1
  descriptor, turning the open's `EACCES` into `EBADF`; each failing call's
  errno is now kept over the clean-up.
- **`Metadata.Update_Entry_Metadata` says why it refused on every host:**
  `ELOOP` for a link, `ENOENT` for another entry than the one expected,
  `EINVAL` for an id out of range (Linux and macOS set none).
- **Linux: `Fs.Special_File_Info_Of` reports a device file's own device**
  (`stx_rdev`), not the volume its node is on (`stx_dev`). Every Linux body
  now reads statx through `Linux_Abi.Statx_Record`, whose names say which
  pair is which; the local copies had them the other way round.
- **Windows: a reparse point that is no link reads as a regular file.**
  `Regular_Files.Open_Read` refused every reparse point; it now refuses
  only a symbolic link or junction (one tag check, `Hostkit.Win32.Is_Held_Link`,
  shared with `Update_Entry_Metadata` and the tree delete), and sets errno on
  every refusal: `ELOOP`, `EISDIR`, `EINVAL`.
- **Windows: an NT or long name reads as Win32 text by one rule.**
  `Windows_Paths.Win32_Form` drops `\??\` or `\\?\` only before a drive or
  `UNC\`; a link's substitute name `\??\Volume{GUID}\` used to come back as the
  relative `Volume{GUID}\`, and `Fs.Real_Path` stripped a volume path's prefix
  the same way. `Read_Link_Target`, `Real_Path`, `Device_Id` and the Recycle
  Bin's `$I` record all use it.
- **Windows: the tree delete puts a read-only attribute back** when the entry
  still will not go once it is dropped, sets errno when a folder cannot be
  listed or a child is not the one listed, and reads its listing from an
  8-byte-aligned buffer.
- **Windows: `Metadata.Device_Id` of a dangling link is unavailable**, as
  POSIX's stat finds nothing to follow to; and its text-hash fallback starts
  from the whole 64-bit FNV-1a offset basis (the value is never stored).
- **Windows: a OneDrive placeholder's permissions can be edited.**
  `Metadata.Update_Entry_Metadata` refused every reparse point; it now reads
  the reparse tag and refuses only a symbolic link or junction, as
  `Fs.Is_Link` does, so a cloud placeholder, a deduplicated file or an
  app-execution alias is the ordinary entry it is to the user.
- **Windows: a volume's name limit and read-only flag are read from any
  path.** `Metadata.Volume_Capacity_Of` found the volume root only for a
  `C:` path; it asks `GetVolumePathNameW` of the long form, so `\\?\`,
  UNC paths and volumes mounted on a folder answer too.
- **Windows: `Metadata.Device_Id` is the volume serial number** of what the
  path names, through any link, as stat's device is -- not a hash of the
  drive or share text, which read a folder-mounted volume as its host
  drive. The text hash stays only for an entry neither it nor its volume
  root can be opened to ask.
- **Windows: `Fs.Read_Link_Target` answers in Win32 form.** A link whose
  print name is empty was read by its substitute name, in NT form
  (`\??\C:\x`, `\??\UNC\server\share`); it now reads `C:\x` and
  `\\server\share`.
- **Windows: refusals say why.** `Fs.Read_Link_Target`,
  `Private_Paths.Restrict_Open_File`, `Ensure_Directory` and making an entry
  private, `Metadata.Set_Exact_Permissions`, `Update_Entry_Metadata` (an
  entry no longer the one asked about, a link, a value out of range, an
  unknown account) and `Durability.Sync_File` (a read-only attribute not put
  back) returned False with errno left as an earlier call had it; each now
  sets errno, as `Hostkit.Errors` promises. `Fs.Delete_Empty_Directory`
  puts a cleared read-only attribute back when the removal is refused.
- **Windows: account names and SDDL are not read as paths.** They went
  through `Windows_Paths.Native`, whose path rules could rewrite a name
  with a `/` or a dot; they are now converted as plain text. The SIDs
  `Metadata` remembers to name an id later are kept in a protected object,
  safe to read from several tasks.
- **macOS: a private place on a volume without ACLs.** `Private_Paths`
  refused when clearing the extended ACL failed with ENOTSUP or EOPNOTSUPP
  (FAT, exFAT, some shares); there is no ACL to clear there, so that is
  success, as on Linux.
- **Sparse copies on Windows stay sparse to the end.** `Finish_Sparse`
  extended the file with `_chsize_s`, which writes zeros and so allocated
  the trailing hole; it now sets the end of file. `Skip_Zeros` issues
  FSCTL_SET_SPARSE once per file rather than for every zero block.
- **On Windows, `Directory_Listing.List` lists a folder past 260
  characters**, with `FindFirstFileW` over the long form rather than GNAT's
  `Ada.Directories` search, and now reports each entry's kind from the
  directory: a symbolic link or junction as a link, anything else a folder
  or a file (every entry was `Unknown`).
- On Windows, `Fs.Create_Link` asks whether a long target is a folder through
  the long form (it made a file link to a folder past 260 characters),
  `Fs.Read_Beneath` opens a long root, `Fs.Own_Executable` answers in UTF-8
  (characters past Latin-1 were dropped and the rest left unencoded), and
  `Metadata.Same_File`, `Metadata.Device_Id` and the mode reading of a long
  path no longer go through GNAT's `Ada.Directories`.

- `Process.Run_Captured` on Linux starts its child as glibc's posix_spawn does -- clone with the
  caller's memory, the caller held until the exec, on a stack of its own, every signal blocked
  meanwhile and the caller's handlers set back to default in the child -- not by fork. fork copied
  the caller's page tables for every program run: a third of the kernel time of a test suite whose
  process held 1.7 GB. The child allocates nothing; everything it opens or runs is made before.
- **`Fs.Delete_Tree_No_Follow` no longer gives up on a folder of more than
  100,000 entries.** It read every name before deleting any, refused past the
  cap, and left the entries already visited deleted. It now deletes in batches
  of that size, reading the folder again from its start after each, on every
  host.
- **On Windows, `Fs.Delete_Tree_No_Follow` deletes read-only files and the
  contents of cloud placeholder folders.** The plain delete disposition refuses
  a read-only file (git marks its objects so); it now asks for
  `FileDispositionInfoEx` with the ignore-read-only and POSIX flags first.
  Every reparse-point folder was treated as a leaf; only symbolic links and
  junctions are now, as `Is_Link` already decided, so a OneDrive folder is
  emptied rather than refused.
- **On arm, powerpc and m68k Linux, a final symbolic link was followed where
  it must not be.** `Lease_Files`, `Private_Paths`, `Fs` (the no-follow tree
  delete and `Read_Beneath`) and `Metadata.Update_Entry_Metadata` spelled
  O_NOFOLLOW and O_DIRECTORY as their x86 numbers, which on those machines are
  O_LARGEFILE and O_DIRECT. They take the machine's values from `Linux_Abi`
  now, and the release check refuses a Linux body that spells either as a
  number.

- A file owned by a uid or gid from 2**31 up (idmapped mounts, NFS's nobody
  at 4294967294) reported no ownership and, on Linux, no permissions either:
  the conversion to Natural raised, and the handler cleared the mode with the
  ownership. Ownership is now an Account_Id, and a failure on the ownership
  side of `File_Mode_And_Ownership` never clears `Mode_Available`.

- **A file another task has open is read all the same.** GNAT's default
  open form refuses a file the program already has open (`Use_Error:
  reopening shared file`), so `Process.Identity_Of` answered "" -- an
  unknown process -- whenever another task was reading the boot's id at
  the same moment. Every open for reading now says `shared=no`
  (`Process.Identity_Of`, the child's stdin file, `Fs`'s mount table).
  Tested with the boot's id held open.

- The suite's link tests no longer pass in silence on a host that refuses
  links: each says so on standard error, and fails where
  `HOSTKIT_TESTS_NEED_LINKS` is set, as CI now sets it on every runner, so the
  Windows job's link race and no-follow parts are known to have run.

- Linux `Durability.Reserve_Space` opens the file for reading and writing, as
  glibc's emulation on file systems without fallocate needs, retries an
  interrupted call, and answers `Not_Supported` where the file system cannot
  reserve rather than `Failed`.

- Linux `Run_Captured`: a stop that found the leader already ended reaped it
  before sending the group its kill, giving its id up while still in use and
  losing how it ended; the leader is now asked without being reaped.
- `Run_Captured (Clean_Wrapper)` says what it does not do: the caller's own
  `/proc/<pid>/environ` stays readable to a program under the same user.

- Linux `Run_Captured` with `Whole_Group`: the program starts in a session of its
  own (`setsid`), with no controlling terminal to stop on; when the group's
  leader ends, what it left running in the group is killed before the leader is
  reaped; and a capture file that cannot be opened ends the child (127) rather
  than letting it write to the caller's terminal.
- `Fs.Own_Executable` on Linux: a program replaced on disk while it runs is
  named without the kernel's ` (deleted)` suffix, so starting itself again
  starts the new copy.

### Added

- **`Parent_Watch.End_With_Parent`**: a child program that should not
  outlive the one that started it ends when that one does -- Linux by the
  kernel's parent-death signal, macOS by a detached thread watching the
  parent; False where the host cannot.
- **`Directory_Listing.List`**: a directory's entries with the kind the
  directory records for each (file, directory, link, other) without
  following a link or asking each entry; `Unknown` where the filesystem or
  host does not say, for the caller to ask itself.
- **`Metadata.Entry_Identity_Of` and `Entry_Revision_Of`**: stable,
  no-follow facts for detecting replacement and change without treating a
  symbolic link as its target. Windows keeps the complete 128-bit file ID.
- **`Metadata.Update_Entry_Metadata`**: change permissions or ownership through
  a held descriptor/handle, optionally requiring a previously captured entry
  identity, and return the old value from that same entry. Symbolic links and
  Windows reparse points are refused.
- **`Hostkit.Lease_Files`**: securely create or open an owner-held lease without
  following links, take shared or exclusive process-lifetime locks, perform
  durable positioned I/O, and verify that a pathname still names the held file.
- **`Hostkit.Private_Paths`**: create an owner-only directory, safely harden an
  existing owned directory without following a link, and restrict an already
  open regular file. POSIX bodies remove inherited ACLs; Windows writes a
  protected owner-only DACL.
- **`Hostkit.Metadata_Copy`**: no-follow capture and application of entry
  timestamps and complete copy metadata. POSIX preserves ownership, modes,
  ACLs, and extended attributes while refusing file capabilities; Windows
  preserves the metadata its filesystem exposes for this operation.
- `Terminal_Control.Show_Control_Keys`: whether the terminal echoes a control
  key as a caret and a letter (ECHOCTL), so a program that reads Esc as a key
  of its own does not leave `^[` on the line. Linux only; elsewhere it answers
  False.
- `Terminal_Control.Set_Echo`: whether the terminal shows what is typed. A
  program that lets its user type ahead while it writes output of its own
  turns echo off for that time and shows the line when it reads it. Linux
  only; elsewhere it answers False.
- `Terminal_Control.Keep_Input_On_Interrupt`: whether Ctrl-C leaves what was typed
  ahead in the terminal's queue. POSIX throws it away with the signal unless
  `NOFLSH` is set; a program that lets its user type the next command while it
  works, and stops that work at Ctrl-C, sets it for the work and clears it
  after. Linux only; elsewhere it answers False rather than claim the input is
  kept.
- **`Fs.Move_No_Replace`**: move an entry atomically without replacing one
  already at the target -- `renameat2 (RENAME_NOREPLACE)` on Linux,
  `renamex_np (RENAME_EXCL)` on macOS, `MoveFileExW` without replacement on
  Windows; unsupported hosts refuse.
- **`Fs.Delete_Tree_No_Follow`**: recursively remove an entry while anchoring
  traversal to open descriptors or handles and verifying child identities.
  Symbolic links and Windows reparse points are removed, never followed.
- **`Spawn.Release`**: let go of a finished, collected process's handle --
  Windows closes it; on POSIX nothing is left after the wait.

- **`Terminal_Control.Enter_Alternate_Screen` and
  `Leave_Alternate_Screen`:** a full-screen list draws on a screen of its own
  and leaves the one there was as it was -- no line it scrolled left behind.

- **`Run_Captured (..., Whole_Group => True)`** starts the program as a
  process group of its own and, on a deadline or a cancellation, stops the
  whole group: a shell killed on its deadline no longer leaves what it
  started running. A process group on POSIX, a job on Windows.

- **`Hostkit.Durability`**: `Sync_File` and `Sync_Directory` put a file's
  contents, or a directory's entries, on the device -- `fsync` on Linux,
  `F_FULLFSYNC` on macOS (`fsync` where the file system does not take it),
  `_commit` on Windows. A directory on Windows, and any host the crate does
  not know, answer `Not_Supported`, never `Synced`.

- `Hostkit.Process.Presence_Of` — whether a process on this machine, by id, is
  still there: `Present`, `Absent`, or `Unknown` where the host did not say.
  POSIX asks with signal 0 (EPERM still counts as there, ESRCH as gone);
  Windows opens the process for its exit code. For a process one did not start
  and cannot wait on — the holder of a lock or a lease that may have died.
- `Hostkit.Command_Line` — the arguments this process was actually started
  with. Windows starts a process with one command-line *string*, and the
  vector a program sees is whatever its C runtime parsed out of it — some
  runtimes expand a wildcard against the current directory on the way, so a
  tool whose arguments are patterns answers about the wrong thing. This asks
  the system (`GetCommandLineW` plus `CommandLineToArgvW`, which expands
  nothing) and splits it here; elsewhere the kernel's vector is untouched and
  `Ada.Command_Line` is the answer.
- `Hostkit.Host` — which host this program is running on, answered by the body
  the build chose rather than by anything an environment can spoof.
- `Hostkit.Fs` — path facts the host answers differently (and that GNAT gets
  wrong on Windows): joining, canonicalising through reparse points and
  symlinks, the search-path delimiter, the executable suffix, the temporary
  directory, the configuration, cache and data directories, and the device that
  reads as nothing.
- `Hostkit.Metadata` — what the filesystem says about a file, including whether
  the mode bits are the host's own or a rendering of an ACL.
- `Hostkit.Descriptors` — pipes, duplication, inheritance, non-blocking mode,
  waiting for readiness, and reads that tell end-of-file from would-block.
- `Hostkit.Spawn` — starting a program the way a shell has to: descriptors the
  caller made, a process group, a terminal's foreground, a session of its own,
  and no wait.
- `Hostkit.Process` — running a program with its output captured under a
  deadline, locating one on the search path, asking one to stop by id, and
  `End_Now`, which hands a status to the host without unwinding.
- `Hostkit.Pty` — a terminal for a child that did not inherit one: a
  pseudo-terminal on POSIX, a pseudo-console on Windows.
- `Hostkit.Terminal_Control` — terminal modes, window size, the foreground
  process group, raw and interruptible modes, and
  `Interrupt_Reaches_A_Busy_Program`, which says whether a spinning program is
  told about Ctrl-C at all.
- `Hostkit.Signals`, `Hostkit.Locks`, `Hostkit.Watch`, `Hostkit.Trash`,
  `Hostkit.Local_Channel`, `Hostkit.Clock`, `Hostkit.Native`,
  `Hostkit.Windows_Command_Line`, `Hostkit.Filesystem_Rules`, `Hostkit.Shell`.
- `Hostkit.Fs.Creation_Mask` and `Set_Creation_Mask` — the permissions a host
  takes away from files a program creates. POSIX calls it the umask and every
  shell exposes it; Windows has no such thing, so both answer False there
  rather than inventing a number. Reading is done by setting and putting back,
  because POSIX has no way to ask, and the comment says so where a reader will
  wonder.
- `Hostkit.Process.Become` — replace the running image, keeping the process:
  what a shell's `exec` does. The process id, the open descriptors, the
  terminal's foreground group and whatever is waiting for this process all stay
  pointed at the program that takes over, which is the whole reason it is not
  "start a child and exit with its status". `execvp` on POSIX, so a name is
  looked up on the search path the way the host does it. Windows refuses:
  CreateProcess makes a *new* process, so anything built on it changes the
  process id and leaves the original waiting or gone — precisely what a caller
  reaching for this is avoiding.
- `Hostkit.Fs.Home_Directory_Of` — another user's home directory by name, which
  is what a shell needs for `~other` and cannot work out for itself: the answer
  is in the host's user database (`getpwnam` on POSIX) and nowhere else. Windows
  answers "" for every account: a profile folder belongs to whoever is logged in,
  and there is no supported way to ask about another one without its credentials
  — guessing at `C:\Users\<name>` is a convention rather than a rule and is
  wrong on a domain-joined machine. A consumer that gets "" leaves the path as
  the user wrote it.
- `Hostkit.Limits` — the resource limits POSIX calls rlimits and every shell
  exposes as `ulimit`: how many files may be open, how many processes a user
  may have, how large a file, a core dump, the stack, the data segment or the
  address space may grow, how much memory may be locked, and how many seconds
  of processor time a process may use. Soft and hard bounds, read and set. The
  numbers behind the names differ between hosts — `RLIMIT_NPROC` is 6 on Linux
  and 7 on macOS, and `RLIMIT_AS` shares its number with `RLIMIT_RSS` on macOS
  — which is why the table lives in a body per host; a consumer that copied one
  header's numbers would have asked the other host about the wrong resource and
  been answered without complaint. Windows has no per-process limits of this
  kind (a job object is a different thing, attached to a set of processes
  rather than inherited by them, and a process cannot lower its own), so
  `Applies` answers False there and both accessors refuse. A case lowers the
  open-file limit and opens files until the host refuses, which is what catches
  a transposed table: reading and setting a wrong number succeeds.
- `Hostkit.Pty.Write_Fails_When_Unheld` — whether a write to a terminal fails
  once nothing holds the device side. Measured on all three hosts by a case
  that starts a child on a terminal, waits for it to exit and then writes:
  macOS refuses the write (`Transfer_Error`), Linux and Windows take the bytes
  into a buffer nobody will read (`Transfer_Ok`). A consumer that did not know
  this read a refusal as a keystroke that never arrived.

### Fixed

- **A group run no longer outlives its caller on Linux.** `Run_Captured`
  with `Whole_Group` starts the program through a small shell that stands
  for the group, and asks the kernel (`PR_SET_PDEATHSIG`) to tell it when
  the caller dies -- `kill -9` included; told, it kills every process in the
  group, what the program started as well. The child's signal mask is also
  cleared before `exec`: a caller that takes its signals on a thread of its
  own (Ada.Interrupts) blocked them in everything it ran, which then could
  not be told to stop. Elsewhere a group run still ends only when it ends.

- **A lock is not handed to a program this one starts** (`O_CLOEXEC`): a
  child that outlived the session kept the lock's file open and held it for
  nobody.
- **`Run_Captured` with one file for both streams** no longer loses output:
  standard output and standard error were each opened on the file and wrote
  over each other; the second is now the first, duplicated.
- **The Windows and macOS bodies build without a word, which nobody could see
  until CI asked.** `alr build` exits 0 with warnings on its output, and a
  platform body only compiles on the platform that owns it — so twenty-four
  complaints had collected in the two bodies a Linux machine never builds:
  redundant `with` clauses, `use type` clauses shadowed by the same clause at
  the top of the file, blank lines in pairs, a `()` aggregate GNAT now calls
  obsolescent, an assignment overwritten before it was read, a `char_array`
  that could be constant, and an orphaned comment header. The build step reads
  its own output now and fails on any line naming a file and a position.

- **The Windows executable-extension test allocates nothing.** Both bodies that
  ask whether a name runs — `Fs.Is_Executable` and `Metadata`'s own — built an
  array of `access constant String` from six `new String'(".exe")` allocations
  on **every call**, none of which anything frees, to hold six literals known
  at compile time. The extension is taken from the last dot and compared.

- `Descriptors.Assign` moves this program's own writing on Windows, not only
  what a child is given. `SetStdHandle` changes the standard handle; a runtime
  that opened its output once goes on writing where it did, so a caller
  redirecting itself got nothing — its own line on the console with the file it
  had redirected to empty. The Windows body now duplicates the handle into a
  runtime descriptor and puts that over the standard one (`_open_osfhandle`,
  `_flushall`, `_dup2`), which is what `dup2` does in a single call elsewhere.
  A case asserts it on every host by writing through `Ada.Text_IO` and reading
  the file back, which is the thing that was silently untrue.

- The macOS body reads macOS's own `struct passwd`. BSD keeps a change time and
  a login class between the group id and the gecos field, and an expiry after
  the shell; a record copied from the Linux body compiles, links, and reads the
  wrong pointer. `Home_Directory` never showed it because it answers from `HOME`
  first — `Home_Directory_Of`, which cannot, answered nothing for `root` on that
  host and correctly on the other two. Found by the tri-platform run, on the
  first commit that asked the question.

- `Spawn.Wait` no longer raises `Constraint_Error` on a Windows exit code above
  `Integer'Last`. Windows exit codes are unsigned 32-bit; a program that ended
  with `-1` came back as `4294967295` and overflowed the conversion. It is now
  read as two's complement, so a caller sees the number the program passed.
- A console is not a pipe: asking one for readiness the way a pipe is asked
  blocked a read that should have returned. Only a key going down with a
  character on it counts as readable.
- Raw mode asks a Windows console for UTF-8, which it otherwise hands over in
  its own code page.
- A child gets an empty signal mask rather than the caller's.
- The pseudo-console's handles reach a child by inheritance, which they did not
  until they were marked inheritable — a child started on a terminal saw
  nothing at all.
- An empty environment variable is absent on Windows, and now says so.
- A saved terminal mode is no longer promised to restore byte-for-byte: macOS
  answers success and reads back something else, so a restore that did not
  restore is refused and the differing byte is named.

## Releasing

There is no release procedure here yet. When there is one, the first thing it
has to decide is what a version means for a crate with one body per operating
system: a change that only a Windows body can see is still a change every
consumer resolves.
