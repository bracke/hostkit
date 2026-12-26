separate (Hostkit_Shell_Cases)
procedure Test_Printing_Is_Windows_Only
  (T : in out AUnit.Test_Cases.Test_Case'Class)
is
   pragma Unreferenced (T);
   Item : Hostkit.Printing.Job;
   Width, Height, Dots_X, Dots_Y : Natural;
   Pixels : constant Ada.Streams.Stream_Element_Array (1 .. 4) := [255, 255, 255, 255];
begin
   --  No printer is named by an empty name, on any host, and nothing is printed without a job.
   Assert (not Hostkit.Printing.Start ("", "test", 1, False, Item), "a job started without a printer");
   Assert (not Hostkit.Printing.Is_Open (Item), "a refused job is open");
   Assert (not Hostkit.Printing.Start ("", "test", (Copies => 2, Sides => Hostkit.Printing.Short_Edge,
                                                    Paper => Hostkit.Printing.A5,
                                                    Orientation => Hostkit.Printing.Landscape), Item),
           "a job with settings started without a printer");
   Assert (not Hostkit.Printing.Is_Open (Item), "a refused job with settings is open");
   Hostkit.Printing.Measure (Item, Width, Height, Dots_X, Dots_Y);
   Assert (Width = 0 and then Height = 0, "a job that is not open has a page");
   Assert (not Hostkit.Printing.Put_Page (Item, 1, 1, Pixels), "a page printed without a job");
   Assert (not Hostkit.Printing.Finish (Item), "a job that is not open finished");
   Hostkit.Printing.Cancel (Item);
   case Hostkit.Host.Current is
      when Hostkit.Host.Windows =>
         --  The spooler may have no printers on a build machine; asking must still work.
         Assert (Natural (Hostkit.Printing.Printers.Length) < 10_000, "an absurd printer list");
      when others =>
         Assert (Hostkit.Printing.Printers.Is_Empty and then Hostkit.Printing.Default_Printer = "",
                 "a host that prints through lp named printers");
         Assert (not Hostkit.Printing.Start ("printer", "test", 1, False, Item),
                 "a host without bound printing started a job");
   end case;
end Test_Printing_Is_Windows_Only;
