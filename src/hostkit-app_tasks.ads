with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;

--  The tasks the system offers on the program's own icon: the taskbar
--  button's jump list on Windows ("Tasks", and a list of its own for the
--  places used last), the Dock icon's menu on macOS. A Linux desktop reads
--  them from the program's desktop entry ("Actions"): the tasks are the
--  shipped entry's own, and the places are added to a copy of it in the
--  user's applications folder ($XDG_DATA_HOME/applications), which hides
--  the shipped one. The copy is marked as written here
--  (X-Hostkit-Generated): a file of the user's own there is left alone. It
--  is written again from the shipped entry at each Set, so an update shows,
--  and it names the program in TryExec, so once the program is gone the
--  desktop passes the copy over.
--
--  On Windows a task chosen starts the program again with its Arguments,
--  as a new process. On macOS it is the running program's to carry out:
--  Take_Chosen hands it back, once.
package Hostkit.App_Tasks is

   --  One task: its title, in the user's language, the arguments the
   --  program is started with to carry it out, on Windows the tooltip, and
   --  on Linux the name of its icon in the desktop's icon theme ("" for
   --  none; elsewhere not used).
   type App_Task is record
      Title       : Ada.Strings.Unbounded.Unbounded_String;
      Arguments   : String_Vectors.Vector;
      Description : Ada.Strings.Unbounded.Unbounded_String;
      Icon        : Ada.Strings.Unbounded.Unbounded_String;
   end record;

   package Task_Vectors is new Ada.Containers.Vectors (Positive, App_Task);

   type Publication is (Published, Not_Installed, Unsupported, Refused);

   --  Publish two categories, returning the host outcome. Windows uses named
   --  categories, the Dock separates sections and Linux flattens the lists,
   --  each set apart by a line where the desktop is KDE's (its menu alone
   --  draws one).
   --  @param Result Published only when the host accepted the update.
   --  @param Tasks Static launcher actions.
   --  @param Recent_Title Heading of the first category.
   --  @param Recent Entries of the first category.
   --  @param Other_Title Heading of the second category.
   --  @param Other Entries of the second category.
   --  @param Desktop_Id Installed desktop filename on Linux.
   procedure Publish
     (Result       : out Publication;
      Tasks        : Task_Vectors.Vector;
      Recent_Title : String;
      Recent       : Task_Vectors.Vector;
      Other_Title  : String;
      Other        : Task_Vectors.Vector;
      Desktop_Id   : String);

   --  Offer Tasks on the program's icon, and Recent under Recent_Title, in
   --  place of any offered before. Call it on the main thread, once the
   --  windowing library is up (on macOS its application delegate takes the
   --  Dock menu), and again whenever Recent changes. Nothing is reported: a
   --  system that will not take them leaves the icon as it was.
   --
   --  @param Tasks The tasks, in the order shown.
   --  @param Recent_Title The heading of the recent list (Windows; the Dock
   --    menu sets it apart with a line).
   --  @param Recent The places used last, freshest first.
   --  @param Desktop_Id The shipped desktop entry's file name, such as
   --    "files.desktop" (Linux; elsewhere not used). "" adds no places.
   procedure Set
     (Tasks        : Task_Vectors.Vector;
      Recent_Title : String := "";
      Recent       : Task_Vectors.Vector := Task_Vectors.Empty_Vector;
      Desktop_Id   : String := "");

   --  The task chosen from the Dock menu since the last call, if any (macOS;
   --  elsewhere a task starts a new process and none is ever chosen). Call
   --  it on the main thread, after the window events of a frame.
   --
   --  @param Found True when a task was chosen.
   --  @param Chosen The task, from Tasks or Recent as last Set.
   procedure Take_Chosen (Found : out Boolean; Chosen : out App_Task);

end Hostkit.App_Tasks;
