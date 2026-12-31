with Hostkit.Descriptors;

--  Working inside a directory held open, so that a name is looked up in the
--  directory that was opened and not in whatever its path leads to by then.
--
--  Checking a path and then using it asks twice about what may be two
--  different things: a directory on the way swapped for a link in between
--  sends the second question elsewhere. Here the open is the check. POSIX
--  looks each name up with openat and O_NOFOLLOW in the descriptor held.
--  Windows opens each entry as itself (FILE_FLAG_OPEN_REPARSE_POINT),
--  refuses a link or junction, and holds it without FILE_SHARE_DELETE: a
--  directory held so, and every directory above it, can be neither renamed
--  nor replaced until it is closed.
--
--  What comes back is a Hostkit.Descriptors.Descriptor, to be read, written
--  and closed there. It is not inherited by a program this one starts.
--
--  A Name is one entry of the directory: a name that is empty, "." or "..",
--  or that holds a separator or a NUL, is refused (on Windows ':' too, which
--  names a stream or a drive).
package Hostkit.Held_Entries is

   --  What was opened, as the open entry itself answers.
   type Entry_Kind is (Regular_File, Directory, Other_Entry);

   --  Open the entry at Path for reading. A link at Path itself is refused;
   --  the directories on the way are the caller's and are followed. Opening a
   --  FIFO or a device never waits.
   --
   --  @param Path Entry to open.
   --  @param Item The open entry, valid only when this returns True.
   --  @param Kind What was opened; Other_Entry when this returns False.
   --  @return True when the entry was opened and its kind is known.
   function Open
     (Path : String;
      Item : out Hostkit.Descriptors.Descriptor;
      Kind : out Entry_Kind) return Boolean;

   --  Open the entry Name of a directory held open, for reading. A link is
   --  refused.
   --
   --  @param Folder Directory opened by Open or Open_In.
   --  @param Name Entry of Folder.
   --  @param Item The open entry, valid only when this returns True.
   --  @param Kind What was opened; Other_Entry when this returns False.
   --  @return True when the entry was opened and its kind is known.
   function Open_In
     (Folder : Hostkit.Descriptors.Descriptor;
      Name   : String;
      Item   : out Hostkit.Descriptors.Descriptor;
      Kind   : out Entry_Kind) return Boolean;

   --  Create the file Name in a directory held open, and open it for writing.
   --  Anything already there, a dangling link included, is a refusal.
   --
   --  @param Folder Directory opened by Open or Open_In.
   --  @param Name File to create.
   --  @param Item The open file, valid only when this returns True.
   --  @return True when the file was created.
   function Create_In
     (Folder : Hostkit.Descriptors.Descriptor;
      Name   : String;
      Item   : out Hostkit.Descriptors.Descriptor) return Boolean;

   --  Give the file From of a directory held open the name To in the same
   --  directory, replacing nothing.
   --
   --  POSIX links the new name and then removes the old one, so a volume
   --  without hard links refuses; when the old name cannot be removed the new
   --  one is taken away again.
   --
   --  @param Folder Directory opened by Open or Open_In.
   --  @param From File to rename.
   --  @param To Its new name; an entry there is a refusal.
   --  @return True when the file has the new name alone.
   function Move_In
     (Folder : Hostkit.Descriptors.Descriptor;
      From   : String;
      To     : String) return Boolean;

   --  Remove the file or link Name of a directory held open. A directory is
   --  refused.
   --
   --  @param Folder Directory opened by Open or Open_In.
   --  @param Name Entry to remove.
   --  @return True when it was removed.
   function Delete_In
     (Folder : Hostkit.Descriptors.Descriptor;
      Name   : String) return Boolean;

end Hostkit.Held_Entries;
