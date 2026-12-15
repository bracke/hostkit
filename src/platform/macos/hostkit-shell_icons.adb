with Ada.Directories;
with Ada.Unchecked_Conversion;
with Ada.Unchecked_Deallocation;
with Interfaces.C;
with Interfaces.C.Strings;
with System;

--  -[NSWorkspace iconForFile:], the icon the Finder shows for a file (an
--  .app bundle's own icon), asked for its best picture at the size wanted
--  (-[NSImage CGImageForProposedRect:context:hints:]) and drawn into an RGBA
--  bitmap of that size (CGBitmapContextCreate, CGContextDrawImage).
--
--  AppKit and CoreGraphics are opened by name at the first call, never
--  linked: a program that never asks for an icon does not load AppKit. Each
--  Objective-C message has an import of objc_msgSend with exactly its own
--  arguments and result, as Hostkit.Trash explains: on Apple silicon a
--  wrong prototype compiles and then reads the wrong registers.
package body Hostkit.Shell_Icons is

   package C renames Interfaces.C;

   use type C.int;
   use type C.size_t;
   use type Interfaces.Unsigned_8;
   use type Interfaces.Unsigned_32;
   use type C.Strings.chars_ptr;
   use type System.Address;

   RTLD_NOW : constant C.int := 2;

   function dlopen (Name : C.Strings.chars_ptr; Flags : C.int) return System.Address
     with Import, Convention => C, External_Name => "dlopen";

   function dlsym (Handle : System.Address; Name : C.Strings.chars_ptr) return System.Address
     with Import, Convention => C, External_Name => "dlsym";

   function Objc_Get_Class (Name : C.char_array) return System.Address
     with Import, Convention => C, External_Name => "objc_getClass";

   function Sel_Register_Name (Name : C.char_array) return System.Address
     with Import, Convention => C, External_Name => "sel_registerName";

   --  [NSWorkspace sharedWorkspace]
   function Send (Receiver : System.Address; Selector : System.Address) return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [NSString stringWithUTF8String:]
   function Send_C_String
     (Receiver : System.Address;
      Selector : System.Address;
      Text     : C.Strings.chars_ptr)
      return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [workspace iconForFile:]
   function Send_Object
     (Receiver : System.Address;
      Selector : System.Address;
      Object   : System.Address)
      return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   --  [image CGImageForProposedRect:context:hints:], the rect by pointer.
   function Send_Proposed_Rect
     (Receiver : System.Address;
      Selector : System.Address;
      Rect     : System.Address;
      Context  : System.Address;
      Hints    : System.Address)
      return System.Address
     with Import, Convention => C, External_Name => "objc_msgSend";

   function Autorelease_Pool_Push return System.Address
     with Import, Convention => C, External_Name => "objc_autoreleasePoolPush";

   procedure Autorelease_Pool_Pop (Pool : System.Address)
     with Import, Convention => C, External_Name => "objc_autoreleasePoolPop";

   --  CGRect: four CGFloats (double on every 64-bit Mac), passed by value to
   --  CGContextDrawImage as C passes it.
   type CG_Rect is record
      X, Y, Width, Height : C.double;
   end record
     with Convention => C_Pass_By_Copy;

   type Color_Space_Create is access function return System.Address
     with Convention => C;
   type Bitmap_Context_Create is access function
     (Data        : System.Address;
      Width       : C.size_t;
      Height      : C.size_t;
      Bits        : C.size_t;
      Row_Bytes   : C.size_t;
      Space       : System.Address;
      Bitmap_Info : Interfaces.Unsigned_32)
      return System.Address
     with Convention => C;
   type Draw_Image is access procedure (Context : System.Address; Rect : CG_Rect; Image : System.Address)
     with Convention => C;
   type Release_Object is access procedure (Object : System.Address)
     with Convention => C;

   function To_Color_Space_Create is new Ada.Unchecked_Conversion (System.Address, Color_Space_Create);
   function To_Bitmap_Context_Create is new Ada.Unchecked_Conversion (System.Address, Bitmap_Context_Create);
   function To_Draw_Image is new Ada.Unchecked_Conversion (System.Address, Draw_Image);
   function To_Release_Object is new Ada.Unchecked_Conversion (System.Address, Release_Object);

   --  kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big: R, G, B, A
   --  in that order in memory, alpha premultiplied (what a bitmap context
   --  with alpha draws into).
   Rgba_Premultiplied : constant Interfaces.Unsigned_32 := 1 + 16#4000#;

   --  The largest side asked for: the Finder's biggest icons are 1024, a
   --  row never wants more than this.
   Largest : constant := 256;

   --  AppKit and CoreGraphics, opened once.
   protected Library is
      procedure Ensure;
      function Ready return Boolean;
      function Space_Create return Color_Space_Create;
      function Context_Create return Bitmap_Context_Create;
      function Draw return Draw_Image;
      function Context_Release return Release_Object;
      function Space_Release return Release_Object;
   private
      Tried, Loaded : Boolean := False;
      Space_Fn      : Color_Space_Create;
      Context_Fn    : Bitmap_Context_Create;
      Draw_Fn       : Draw_Image;
      Release_Ctx   : Release_Object;
      Release_Space : Release_Object;
   end Library;

   protected body Library is
      procedure Ensure is
         function Open (Path : String) return System.Address is
            Text   : C.Strings.chars_ptr := C.Strings.New_String (Path);
            Result : constant System.Address := dlopen (Text, RTLD_NOW);
         begin
            C.Strings.Free (Text);
            return Result;
         end Open;

         function Symbol (Handle : System.Address; Name : String) return System.Address is
            Text   : C.Strings.chars_ptr := C.Strings.New_String (Name);
            Result : constant System.Address := dlsym (Handle, Text);
         begin
            C.Strings.Free (Text);
            return Result;
         end Symbol;

         App_Kit, Graphics : System.Address;
      begin
         if Tried then
            return;
         end if;
         Tried := True;
         App_Kit := Open ("/System/Library/Frameworks/AppKit.framework/AppKit");
         Graphics := Open ("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics");
         if App_Kit = System.Null_Address or else Graphics = System.Null_Address then
            return;
         end if;
         declare
            Found : constant array (1 .. 5) of System.Address :=
              [Symbol (Graphics, "CGColorSpaceCreateDeviceRGB"), Symbol (Graphics, "CGBitmapContextCreate"),
               Symbol (Graphics, "CGContextDrawImage"), Symbol (Graphics, "CGContextRelease"),
               Symbol (Graphics, "CGColorSpaceRelease")];
         begin
            if (for some A of Found => A = System.Null_Address) then
               return;
            end if;
            Space_Fn := To_Color_Space_Create (Found (1));
            Context_Fn := To_Bitmap_Context_Create (Found (2));
            Draw_Fn := To_Draw_Image (Found (3));
            Release_Ctx := To_Release_Object (Found (4));
            Release_Space := To_Release_Object (Found (5));
            Loaded := True;
         end;
      end Ensure;

      function Ready return Boolean is (Loaded);
      function Space_Create return Color_Space_Create is (Space_Fn);
      function Context_Create return Bitmap_Context_Create is (Context_Fn);
      function Draw return Draw_Image is (Draw_Fn);
      function Context_Release return Release_Object is (Release_Ctx);
      function Space_Release return Release_Object is (Release_Space);
   end Library;

   type Byte_Array is array (Natural range <>) of Interfaces.Unsigned_8
     with Convention => C;
   type Byte_Array_Access is access Byte_Array;
   procedure Free is new Ada.Unchecked_Deallocation (Byte_Array, Byte_Array_Access);

   function Supported return Boolean is (True);

   procedure Icon_Of
     (Path   : String;
      Size   : Positive;
      Width  : out Natural;
      Height : out Natural;
      Rgba   : out Byte_Vectors.Vector)
   is
      Side    : constant Natural := Positive'Min (Size, Largest);
      Pool    : System.Address := System.Null_Address;
      C_Path  : C.Strings.chars_ptr := C.Strings.Null_Ptr;
      Bits    : Byte_Array_Access;
      Space   : System.Address := System.Null_Address;
      Context : System.Address := System.Null_Address;

      procedure Clean_Up is
      begin
         if Context /= System.Null_Address then
            Library.Context_Release.all (Context);
            Context := System.Null_Address;
         end if;
         if Space /= System.Null_Address then
            Library.Space_Release.all (Space);
            Space := System.Null_Address;
         end if;
         Free (Bits);
         if C_Path /= C.Strings.Null_Ptr then
            C.Strings.Free (C_Path);
         end if;
         if Pool /= System.Null_Address then
            Autorelease_Pool_Pop (Pool);
            Pool := System.Null_Address;
         end if;
      end Clean_Up;
   begin
      Width := 0;
      Height := 0;
      Rgba.Clear;
      --  The Finder gives a generic document icon for a name that is not
      --  there; a missing file has no icon here, as on Windows.
      if not Ada.Directories.Exists (Path) then
         return;
      end if;
      Library.Ensure;
      if not Library.Ready then
         return;
      end if;
      Pool := Autorelease_Pool_Push;
      C_Path := C.Strings.New_String (Path);
      declare
         Workspace : constant System.Address :=
           Send (Objc_Get_Class (C.To_C ("NSWorkspace")), Sel_Register_Name (C.To_C ("sharedWorkspace")));
         Name : constant System.Address :=
           Send_C_String (Objc_Get_Class (C.To_C ("NSString")), Sel_Register_Name (C.To_C ("stringWithUTF8String:")),
                          C_Path);
         Image : System.Address := System.Null_Address;
         Bounds : aliased CG_Rect := (0.0, 0.0, C.double (Side), C.double (Side));
         Picture : System.Address := System.Null_Address;
         Any_Ink : Boolean := False;
      begin
         if Workspace /= System.Null_Address and then Name /= System.Null_Address then
            Image := Send_Object (Workspace, Sel_Register_Name (C.To_C ("iconForFile:")), Name);
         end if;
         if Image /= System.Null_Address then
            Picture :=
              Send_Proposed_Rect
                (Image, Sel_Register_Name (C.To_C ("CGImageForProposedRect:context:hints:")),
                 Bounds'Address, System.Null_Address, System.Null_Address);
         end if;
         if Picture = System.Null_Address then
            Clean_Up;
            return;
         end if;
         Bits := new Byte_Array'(0 .. 4 * Side * Side - 1 => 0);
         Space := Library.Space_Create.all;
         if Space /= System.Null_Address then
            Context :=
              Library.Context_Create.all
                (Bits.all'Address, C.size_t (Side), C.size_t (Side), 8, C.size_t (4 * Side), Space,
                 Rgba_Premultiplied);
         end if;
         if Context = System.Null_Address then
            Clean_Up;
            return;
         end if;
         --  A bitmap context's first row in memory is the picture's top row.
         Library.Draw.all (Context, Bounds, Picture);
         Rgba.Set_Length (Ada.Containers.Count_Type (4 * Side * Side));
         for I in 0 .. Side * Side - 1 loop
            declare
               A : constant Interfaces.Unsigned_8 := Bits (4 * I + 3);

               --  A premultiplied channel made straight again.
               function Straight (Value : Interfaces.Unsigned_8) return Interfaces.Unsigned_8 is
                 (if A = 0 then 0
                  elsif A = 255 then Value
                  else Interfaces.Unsigned_8
                         (Natural'Min (255, (Natural (Value) * 255 + Natural (A) / 2) / Natural (A))));
            begin
               Rgba.Replace_Element (4 * I, Straight (Bits (4 * I)));
               Rgba.Replace_Element (4 * I + 1, Straight (Bits (4 * I + 1)));
               Rgba.Replace_Element (4 * I + 2, Straight (Bits (4 * I + 2)));
               Rgba.Replace_Element (4 * I + 3, A);
               Any_Ink := Any_Ink or else A > 0;
            end;
         end loop;
         if Any_Ink then
            Width := Side;
            Height := Side;
         else
            Rgba.Clear;
         end if;
      end;
      Clean_Up;
   exception
      when others =>
         Width := 0;
         Height := 0;
         Rgba.Clear;
         Clean_Up;
   end Icon_Of;

end Hostkit.Shell_Icons;
