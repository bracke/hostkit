with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;

--  The tasks the system offers on the program's own icon: the taskbar
--  button's jump list on Windows ("Tasks", and a list of its own for the
--  places used last), the Dock icon's menu on macOS. A Linux desktop reads
--  its tasks from the program's desktop entry ("Actions"), which the
--  program ships; nothing is set at run time there.
--
--  On Windows a task chosen starts the program again with its Arguments,
--  as a new process. On macOS it is the running program's to carry out:
--  Take_Chosen hands it back, once.
package Hostkit.App_Tasks is

   --  One task: its title, in the user's language, the arguments the
   --  program is started with to carry it out, and on Windows the tooltip.
   type App_Task is record
      Title       : Ada.Strings.Unbounded.Unbounded_String;
      Arguments   : String_Vectors.Vector;
      Description : Ada.Strings.Unbounded.Unbounded_String;
   end record;

   package Task_Vectors is new Ada.Containers.Vectors (Positive, App_Task);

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
   procedure Set
     (Tasks        : Task_Vectors.Vector;
      Recent_Title : String := "";
      Recent       : Task_Vectors.Vector := Task_Vectors.Empty_Vector);

   --  The task chosen from the Dock menu since the last call, if any (macOS;
   --  elsewhere a task starts a new process and none is ever chosen). Call
   --  it on the main thread, after the window events of a frame.
   --
   --  @param Found True when a task was chosen.
   --  @param Chosen The task, from Tasks or Recent as last Set.
   procedure Take_Chosen (Found : out Boolean; Chosen : out App_Task);

end Hostkit.App_Tasks;
