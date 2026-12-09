MODULE Out;

  (* PLAN.md Phase 16 step 3 (doc/developer/vax-macro32-backend.md, section
     14, item 2): a minimal Out for VAX/VMS, pulled forward from step 4 so
     that step 3's fixtures can print what they do on LLVM. Open, Flush,
     Char, String, Ln, Int and Hex, with the interface and the output of
     rtl/llvm/Out.Mod (FormattedText's Int and Hex); HexDigits since voc
     5.4.3 (2026-12-08). Real, LongReal, Ten
     and IsConsole, which complete the interface, came with Phase 17 step 3
     (section 19.7, proposal 3): the text of a real is FormattedText's, as
     on LLVM, and IsConsole asks $GETDVIW whether SYS$OUTPUT is a
     terminal. Card and CardHex, poc's, write a value of the unsigned
     types (section 20, proposal 9).

     The formatting is FormattedOutput's, shared with Err as on LLVM
     (section 19.9, proposal 2). It writes to SYS$OUTPUT through
     LineOutput (step 4, section 15): a line is kept until Ln and written
     as one record, and one not ended by Ln when the program ends is written by
     an exit handler. Flush writes the line so far to a terminal without
     ending it, so that VT100's sequences reach the screen when they are
     sent (POC_FLUSH_OUTPUT; section 19.17, proposal 2); to a file it
     does nothing, since writing part of a line would end the record
     there. *)

  IMPORT SYSTEM, LineOutput, FormattedOutput;

  CONST
    stream = LineOutput.output;

  TYPE
    DeviceName = ARRAY 16 OF CHAR;

  VAR
    (* whether the stream is a terminal *)
    IsConsole-: BOOLEAN;

  PROCEDURE ["VMS"] POC_IS_TERMINAL(VAR name: DeviceName; length: INTEGER): INTEGER;
  PROCEDURE ["VMS"] POC_FLUSH_OUTPUT;

  (* Initializes the output stream; there is nothing to do. *)
  PROCEDURE Open*;
  BEGIN
  END Open;

  (* To a terminal, the line so far, which Ln or the program's end then
     ends; to anything else nothing, Ln ending the record. *)
  PROCEDURE Flush*;
  BEGIN
    POC_FLUSH_OUTPUT
  END Flush;

  PROCEDURE Char*(ch: CHAR);
  BEGIN
    FormattedOutput.Char(stream, ch)
  END Char;

  (* The characters of str up to its 0X (all of it if it has none), without
     the 0X. *)
  PROCEDURE String*(str: ARRAY OF CHAR);
  BEGIN
    FormattedOutput.String(stream, str)
  END String;

  PROCEDURE Ln*;
  BEGIN
    FormattedOutput.Ln(stream)
  END Ln;

  (* x in decimal, right-aligned in a field n characters wide: padded with
     blanks on the left if it takes fewer, written whole if it takes more.
     No plus sign. *)
  PROCEDURE Int*(x, n: HUGEINT);
  BEGIN
    FormattedOutput.Int(stream, x, n)
  END Int;

  (* A blank, then i's low 32 bits as eight hexadecimal digits, upper
     case, in either size model: ETH Oberon's Out.Hex, which voc's is
     since 5.4.3. Until 2026-12-08 poc's Hex was voc's before 5.4.3,
     Hex(x, n), which HexDigits now is but for a negative x or an n
     outside 1..16. *)
  PROCEDURE Hex*(i: LONGINT);
  BEGIN
    FormattedOutput.Hex(stream, i)
  END Hex;

  (* x as hexadecimal digits, upper case: as many as x needs, its 64 bits
     read as unsigned (all 16 if x is negative), with zeros before them to
     make n if they are fewer; an n that is not positive is taken as 8.
     voc's HexDigits (5.4.3). *)
  PROCEDURE HexDigits*(x, n: HUGEINT);
  BEGIN
    FormattedOutput.HexDigits(stream, x, n)
  END HexDigits;

  (* x, of any CARD type, in decimal, right-aligned in a field n characters
     wide, as Int (AGENTS.md, "Unsigned integer types") *)
  PROCEDURE Card*(x: SYSTEM.CARD64; n: HUGEINT);
  BEGIN
    FormattedOutput.Card(stream, SYSTEM.VAL(HUGEINT, x), n)
  END Card;

  (* x, of any CARD type, as hexadecimal digits, upper case, at least n of
     them (n is taken to be within 1..16), and as many as x needs if that
     is more *)
  PROCEDURE CardHex*(x: SYSTEM.CARD64; n: HUGEINT);
  BEGIN
    FormattedOutput.CardHex(stream, SYSTEM.VAL(HUGEINT, x), n)
  END CardHex;

  (* 10^e for e >= 0, by repeated squaring - exact up to 10^22; up to
     10^307, past which G_floating overflows *)
  PROCEDURE Ten*(e: INTEGER): LONGREAL;
  BEGIN
    RETURN FormattedOutput.Ten(e)
  END Ten;

  (* x in exponential form (d.dddE+dd), right-aligned in a field of n
     characters: as many digits as fit, from 2 to 9, at least 6 generated
     to drop trailing zeros from. A plus sign of the mantissa is not
     written. *)
  PROCEDURE Real*(x: REAL; n: INTEGER);
  BEGIN
    FormattedOutput.Real(stream, x, n)
  END Real;

  (* The same for a LONGREAL, with D and a three-digit exponent, and up to
     17 digits. *)
  PROCEDURE LongReal*(x: LONGREAL; n: INTEGER);
  BEGIN
    FormattedOutput.LongReal(stream, x, n)
  END LongReal;

  PROCEDURE FindConsole;
    VAR name: DeviceName;
  BEGIN
    name := "SYS$OUTPUT";
    IsConsole := POC_IS_TERMINAL(name, 10) = 1
  END FindConsole;

BEGIN
  FindConsole
END Out.
