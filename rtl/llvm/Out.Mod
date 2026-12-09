MODULE Out;

  (* PLAN.md Phase 10 step 5: the Oakwood Guidelines' Out module, formatted
     output to the standard output stream, with voc's interface (src/
     runtime/Out.Mod): Open, Flush, Char, String, Int, Hex, HexDigits, Ln,
     Real, LongReal, and voc's Ten and IsConsole; and poc's Card and CardHex,
     which write a value of the unsigned types. It is the module poc's own
     Diagnostics.Mod prints through (Char, String, Int, Ln).

     The formatting is FormattedOutput's, shared with Err (Phase 11 A26),
     which writes the same to standard error. Like Console it is unbuffered:
     every call has written its output when it returns, so Out, Err and
     Console (and the trap messages) interleave in the order of the calls,
     and nothing is lost when a program ends without a Ln. Flush and Open
     therefore do nothing. voc buffers 128 characters and flushes at each
     line end.

     Where this differs from voc's (the numbers are those of vishap-bugs,
     ~/Repos/Oberon/vishap-bugs):
     - Real and LongReal are correctly rounded (Phase 11 step 2, inventory
       A3): the digits are the exact decimal expansion of the number,
       rounded to nearest, ties to even (RealDigits), and the exponent is
       that of the rounded digits (30, 32). The layout, the digit counts
       and the dropping of trailing zeros are voc's; a denormal prints its
       digits (31). The reading of text, In's, is the C library's, which is
       correct. *)

  IMPORT SYSTEM, FileDescriptorOutput, FormattedOutput;

  CONST
    standardOutput = FileDescriptorOutput.standardOutput;

  VAR
    (* whether the stream is a terminal *)
    IsConsole-: BOOLEAN;

  (* Initializes the output stream; there is nothing to do. *)
  PROCEDURE Open*;
  BEGIN
  END Open;

  (* Nothing is buffered, so there is nothing to flush. *)
  PROCEDURE Flush*;
  BEGIN
  END Flush;

  PROCEDURE Char*(ch: CHAR);
  BEGIN
    FormattedOutput.Char(standardOutput, ch)
  END Char;

  (* The characters of str up to its 0X (all of it if it has none), without
     the 0X. *)
  PROCEDURE String*(str: ARRAY OF CHAR);
  BEGIN
    FormattedOutput.String(standardOutput, str)
  END String;

  PROCEDURE Ln*;
  BEGIN
    FormattedOutput.Ln(standardOutput)
  END Ln;

  (* x in decimal, right-aligned in a field n characters wide: padded with
     blanks on the left if it takes fewer, written whole if it takes more.
     No plus sign. *)
  PROCEDURE Int*(x, n: HUGEINT);
  BEGIN
    FormattedOutput.Int(standardOutput, x, n)
  END Int;

  (* A blank, then i's low 32 bits as eight hexadecimal digits, upper
     case, in either size model: ETH Oberon's Out.Hex, which voc's is
     since 5.4.3. Until 2026-12-08 poc's Hex was voc's before 5.4.3,
     Hex(x, n), which HexDigits now is but for a negative x or an n
     outside 1..16. *)
  PROCEDURE Hex*(i: LONGINT);
  BEGIN
    FormattedOutput.Hex(standardOutput, i)
  END Hex;

  (* x as hexadecimal digits, upper case: as many as x needs, its 64 bits
     read as unsigned (all 16 if x is negative), with zeros before them to
     make n if they are fewer; an n that is not positive is taken as 8.
     voc's HexDigits (5.4.3). *)
  PROCEDURE HexDigits*(x, n: HUGEINT);
  BEGIN
    FormattedOutput.HexDigits(standardOutput, x, n)
  END HexDigits;

  (* x, of any CARD type, in decimal, right-aligned in a field n characters
     wide, as Int (AGENTS.md, "Unsigned integer types") *)
  PROCEDURE Card*(x: SYSTEM.CARD64; n: HUGEINT);
  BEGIN
    FormattedOutput.Card(standardOutput, SYSTEM.VAL(HUGEINT, x), n)
  END Card;

  (* x, of any CARD type, as hexadecimal digits, upper case, at least n of
     them (n is taken to be within 1..16), and as many as x needs if that
     is more *)
  PROCEDURE CardHex*(x: SYSTEM.CARD64; n: HUGEINT);
  BEGIN
    FormattedOutput.CardHex(standardOutput, SYSTEM.VAL(HUGEINT, x), n)
  END CardHex;

  (* 10^e for e >= 0, by repeated squaring - exact up to 10^22 *)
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
    FormattedOutput.Real(standardOutput, x, n)
  END Real;

  (* The same for a LONGREAL, with D and a three-digit exponent, and up to
     17 digits. *)
  PROCEDURE LongReal*(x: LONGREAL; n: INTEGER);
  BEGIN
    FormattedOutput.LongReal(standardOutput, x, n)
  END LongReal;

BEGIN
  IsConsole := FileDescriptorOutput.IsTerminal(standardOutput)
END Out.
