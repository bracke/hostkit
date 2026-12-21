with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;

--  The tasks the system offers on the program's own icon: the taskbar
--  button's jump list on Windows ("Tasks"), the Dock icon's menu on macOS.
--  A Linux desktop reads them from the program's desktop entry (its
--  "Actions"), which the program ships; nothing is set at run time there.
--
--  On Windows a task chosen starts the program again with its Arguments,
--  as a new process. On macOS it is the running program's to carry out:
--  Take_Chosen says which, once.
package Hostkit.App_Tasks is

   --  One task: its title, in the user's language, and on Windows the
   --  arguments the program is started with to carry it out.
   type App_Task is record
      Title     : Ada.Strings.Unbounded.Unbounded_String;
      Arguments : Ada.Strings.Unbounded.Unbounded_String;
   end record;

   package Task_Vectors is new Ada.Containers.Vectors (Positive, App_Task);

   --  Offer Tasks on the program's icon, in place of any offered before.
   --  Call it on the main thread, once the windowing library is up (on
   --  macOS its application delegate takes the Dock menu). Nothing is
   --  reported: a system that will not take them leaves the icon as it was.
   --
   --  @param Tasks The tasks, in the order shown.
   procedure Set (Tasks : Task_Vectors.Vector);

   --  The task chosen from the Dock menu since the last call, if any (macOS;
   --  elsewhere a task starts a new process and this is always 0). Call it
   --  on the main thread, after the window events of a frame.
   --
   --  @return Its place in the Tasks last Set, counted from 1; 0 for none.
   function Take_Chosen return Natural;

end Hostkit.App_Tasks;
