with Ada.Strings.Unbounded;

--  Secrets kept for the user by the system's keyring: the Secret Service
--  on Linux (GNOME Keyring, KWallet), the login Keychain on macOS and the
--  Credential Manager on Windows. A secret is known by a service and an
--  account, both text, and is itself at most Max_Secret bytes.
--
--  Each call may have to wait for the keyring to be unlocked, which can
--  mean the system asking the user for a password: call these from a task
--  of their own, never from a loop that draws a window. A call gives up
--  after Max_Wait seconds.
package Hostkit.Secrets is

   Max_Name : constant := 256;
   Max_Secret : constant := 2_048;
   Max_Wait : constant := 120;

   type Outcome is
     (Done,
      --  Nothing is kept under that service and account.
      Not_Found,
      --  No keyring answers, or it has nowhere to keep a secret.
      Unavailable,
      --  The user declined to unlock the keyring, or the system refused.
      Denied,
      --  A service, account or secret too long or empty, or another fault.
      Failed);

   --  Whether a keyring answers at all, without unlocking it.
   function Available return Boolean;

   --  Keeps Secret under Service and Account, replacing what was kept
   --  there. Label is what the keyring shows the user (default: Service).
   function Save (Service, Account, Secret : String; Label : String := "") return Outcome;

   --  The secret kept under Service and Account, else Null_Unbounded_String.
   procedure Find
     (Service, Account : String;
      Secret : out Ada.Strings.Unbounded.Unbounded_String;
      Result : out Outcome);

   --  Removes what is kept under Service and Account: Not_Found when there
   --  was nothing.
   function Forget (Service, Account : String) return Outcome;

   --  Whether Service, Account and Secret may be kept: not empty, within
   --  their limits, and (names) without control characters.
   function Valid (Service, Account, Secret : String) return Boolean is
     (Service'Length in 1 .. Max_Name and then Account'Length in 1 .. Max_Name
      and then Secret'Length in 1 .. Max_Secret
      and then (for all C of Service => C >= ' ' and then C /= Character'Val (127))
      and then (for all C of Account => C >= ' ' and then C /= Character'Val (127)));

end Hostkit.Secrets;
