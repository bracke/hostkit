with Ada.Streams;
with System;

--  Printing pages as pictures, inside the program.
--
--  Windows prints through GDI: a device context of the printer's driver takes each page as a
--  device-independent bitmap, and the spooler holds the job. Windows has no program a caller
--  could hand a PDF to without a shell. Linux and macOS print through CUPS, whose lp and lpstat
--  a caller starts, giving it the PDF itself, so the printer's own filters draw it; libcups is
--  not bound here. There every call refuses, deliberately, rather than pretend to print.
package Hostkit.Printing is

   --  Most pixels one page takes (64 Mpx: 256 MiB as a bitmap).
   Most_Pixels : constant := 64 * 1024 * 1024;

   --  The printers a job can be sent to, by the names Start takes.
   --
   --  Windows: EnumPrintersW at level 4 over local printers and printer connections.
   --  Linux, macOS and unsupported hosts: none.
   --
   --  @return The printers' names, UTF-8.
   function Printers return String_Vectors.Vector;

   --  The printer jobs go to when none is chosen.
   --
   --  Windows: GetDefaultPrinterW. Elsewhere, and when there is none: empty.
   --
   --  @return Its name, UTF-8, or empty.
   function Default_Printer return String;

   --  One print job, from Start until Finish or Cancel.
   type Job is limited private;

   --  Whether a job was started and not yet finished or cancelled.
   --  @param Item The job.
   --  @return True while pages can be added.
   function Is_Open (Item : Job) return Boolean;

   --  The paper a job asks for; Printer_Paper keeps the printer's own.
   type Paper_Size is (Printer_Paper, A4, Letter, Legal, A3, A5);
   --  How a job's pages lie on the paper; Printer_Orientation keeps the printer's own.
   type Paper_Orientation is (Printer_Orientation, Portrait, Landscape);
   --  Which sides of the paper a job prints on, and which edge a two-sided job turns on.
   type Paper_Sides is (One_Sided, Long_Edge, Short_Edge);

   --  What a job asks the printer for. The driver may refuse a setting it cannot do and keep
   --  its own; the job still starts.
   --  @field Copies How many copies the printer makes, 1 .. 999.
   --  @field Sides One or both sides, and the edge to turn on.
   --  @field Paper The paper.
   --  @field Orientation Portrait or landscape.
   type Job_Settings is record
      Copies      : Positive := 1;
      Sides       : Paper_Sides := One_Sided;
      Paper       : Paper_Size := Printer_Paper;
      Orientation : Paper_Orientation := Printer_Orientation;
   end record;

   --  Start a job with settings.
   --
   --  Windows: OpenPrinterW and DocumentPropertiesW give the printer's own settings, with the
   --  copies, duplex mode, paper size and orientation set where the driver offers them;
   --  CreateDCW on the WINSPOOL driver with those settings, then StartDocW with the title.
   --  Linux, macOS and unsupported hosts: False.
   --
   --  @param Printer The printer's name, UTF-8, as Printers gives it.
   --  @param Title The job's name in the printer's queue, UTF-8.
   --  @param Settings What the job asks for.
   --  @param Item The job, open only when this returns True.
   --  @return True when the spooler took the job.
   function Start (Printer, Title : String; Settings : Job_Settings; Item : out Job) return Boolean;

   --  Start a job.
   --
   --  Windows: OpenPrinterW and DocumentPropertiesW give the printer's own settings, with the
   --  copies and the duplex mode set where the driver offers them; CreateDCW on the WINSPOOL
   --  driver with those settings, then StartDocW with the title. Linux, macOS and unsupported
   --  hosts: False.
   --
   --  @param Printer The printer's name, UTF-8, as Printers gives it.
   --  @param Title The job's name in the printer's queue, UTF-8.
   --  @param Copies How many copies the printer makes, 1 .. 999.
   --  @param Two_Sided Print on both sides, turning on the long edge.
   --  @param Item The job, open only when this returns True.
   --  @return True when the spooler took the job.
   function Start
     (Printer, Title : String; Copies : Positive; Two_Sided : Boolean; Item : out Job) return Boolean;

   --  The printable area of the job's pages in device pixels, and the device's resolution.
   --
   --  Windows: GetDeviceCaps with HORZRES, VERTRES, LOGPIXELSX and LOGPIXELSY.
   --
   --  @param Item An open job.
   --  @param Width Printable width in pixels; 0 for a job that is not open.
   --  @param Height Printable height in pixels.
   --  @param Dots_X Pixels per inch across.
   --  @param Dots_Y Pixels per inch down.
   procedure Measure (Item : Job; Width, Height, Dots_X, Dots_Y : out Natural);

   --  Print one page: the picture scaled to fit the printable area, keeping its proportions,
   --  centred.
   --
   --  Windows: StartPage, StretchDIBits of the rows as blue, green, red with HALFTONE stretching,
   --  then EndPage.
   --
   --  @param Item An open job.
   --  @param Width The picture's width in pixels.
   --  @param Height Its height in pixels.
   --  @param Pixels Width * Height pixels of four bytes each (red, green, blue, alpha), top row
   --  first; alpha is ignored, so a page is drawn opaque.
   --  @return True when the page was spooled.
   function Put_Page (Item : Job; Width, Height : Positive; Pixels : Ada.Streams.Stream_Element_Array) return Boolean;

   --  End the job, so the spooler prints it. Windows: EndDoc, then DeleteDC.
   --  @param Item The job; closed afterwards either way.
   --  @return True when the spooler took the whole job.
   function Finish (Item : in out Job) return Boolean;

   --  Throw the job away. Windows: AbortDoc, then DeleteDC. A job that is not open: nothing.
   --  @param Item The job; closed afterwards.
   procedure Cancel (Item : in out Job);

private

   type Job is limited record
      Context : System.Address := System.Null_Address;
   end record;

end Hostkit.Printing;
