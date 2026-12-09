MODULE Err;

  (* Phase 11 A26: Out's interface - Open, Flush, Char, String, Int, Hex,
     HexDigits, Card, CardHex, Ln, Real, LongReal, Ten and IsConsole - writing to the standard error
     stream (descriptor 2) instead of standard output, for messages that
     must not mix with a program's output when it is redirected. voc has no
     such module; the names and what each procedure prints are Out's (see
     Out.Mod), and both write through FormattedOutput.

     Unbuffered, as C's stderr is: every call has written its output when
     it returns, so nothing is lost when a program ends without a Ln or is
     stopped by a trap, and on a terminal Err and Out appear in the order of
     the calls. Flush and Open do nothing. IsConsole says whether standard
     error is a terminal. *)

  IMPORT SYSTEM, FileDescriptorOutput, FormattedOutput, CardinalTypes;

  CONST
    standardError = FileDescriptorOutput.standardError;

  VAR
    (* whether the stream is a terminal *)
    IsConsole-: BOOLEAN;

  (* Initializes the error stream; there is nothing to do. *)
  PROCEDURE Open*;
  BEGIN
  END Open;

  (* Nothing is buffered, so there is nothing to flush. *)
  PROCEDURE Flush*;
  BEGIN
  END Flush;

  PROCEDURE Char*(ch: CHAR);
  BEGIN
    FormattedOutput.Char(standardError, ch)
  END Char;

  (* The characters of str up to its 0X (all of it if it has none), without
     the 0X. *)
  PROCEDURE String*(str: ARRAY OF CHAR);
  BEGIN
    FormattedOutput.String(standardError, str)
  END String;

  PROCEDURE Ln*;
  BEGIN
    FormattedOutput.Ln(standardError)
  END Ln;

  (* x in decimal, right-aligned in a field n characters wide: padded with
     blanks on the left if it takes fewer, written whole if it takes more.
     No plus sign. *)
  PROCEDURE Int*(x, n: HUGEINT);
  BEGIN
    FormattedOutput.Int(standardError, x, n)
  END Int;

  (* A blank, then i's low 32 bits as eight hexadecimal digits, upper
     case, in either size model: ETH Oberon's Out.Hex, which voc's is
     since 5.4.3. Until 2026-12-08 poc's Hex was voc's before 5.4.3,
     Hex(x, n), which HexDigits now is but for a negative x or an n
     outside 1..16. *)
  PROCEDURE Hex*(i: LONGINT);
  BEGIN
    FormattedOutput.Hex(standardError, i)
  END Hex;

  (* x as hexadecimal digits, upper case: as many as x needs, its 64 bits
     read as unsigned (all 16 if x is negative), with zeros before them to
     make n if they are fewer; an n that is not positive is taken as 8.
     voc's HexDigits (5.4.3). *)
  PROCEDURE HexDigits*(x, n: HUGEINT);
  BEGIN
    FormattedOutput.HexDigits(standardError, x, n)
  END HexDigits;

  (* x, of any CARD type, in decimal, right-aligned in a field n characters
     wide, as Int (AGENTS.md, "Unsigned integer types"). Its type,
     CardinalTypes.Card64, is SYSTEM.CARD64, under a name voc can compile
     for Stage 0 (see CardinalTypes). *)
  PROCEDURE Card*(x: CardinalTypes.Card64; n: HUGEINT);
  BEGIN
    FormattedOutput.Card(standardError, SYSTEM.VAL(HUGEINT, x), n)
  END Card;

  (* x, of any CARD type, as hexadecimal digits, upper case, at least n of
     them (n is taken to be within 1..16), and as many as x needs if that
     is more *)
  PROCEDURE CardHex*(x: CardinalTypes.Card64; n: HUGEINT);
  BEGIN
    FormattedOutput.CardHex(standardError, SYSTEM.VAL(HUGEINT, x), n)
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
    FormattedOutput.Real(standardError, x, n)
  END Real;

  (* The same for a LONGREAL, with D and a three-digit exponent, and up to
     17 digits. *)
  PROCEDURE LongReal*(x: LONGREAL; n: INTEGER);
  BEGIN
    FormattedOutput.LongReal(standardError, x, n)
  END LongReal;

BEGIN
  IsConsole := FileDescriptorOutput.IsTerminal(standardError)
END Err.
