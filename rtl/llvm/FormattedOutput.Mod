MODULE FormattedOutput;

  (* Phase 11 A26: the formatting behind Out (standard output) and Err
     (standard error), written once, with the descriptor to write to as
     every procedure's first parameter. Internal, like RealDigits: a program
     imports Out or Err. What each procedure prints, and how that differs
     from voc's Out, is described in Out.Mod; Int is Console.Int's. The
     text of each number is FormattedText's, which OutStr appends to a
     string (Phase 15's "Ongoing library enhancements" 1); this module pads
     it to its field and writes it.

     Nothing is buffered: every call has written its output when it returns,
     so Out, Err, Console and the trap messages come out in the order of the
     calls, and nothing is lost when a program ends without a Ln or is
     stopped by a trap. The writing itself is FileDescriptorOutput's (Phase
     11 D11), so that voc compiles this module too, over its own version of
     that one (rtl/voc), for Stage 0's Err. *)

  IMPORT SYSTEM, FileDescriptorOutput, FormattedText;

  CONST
    newline = 0AX;
    fillChunk = 32; (* how many characters Repeated writes at a time *)

  (* ch *)
  PROCEDURE Char*(descriptor: SYSTEM.INT32; ch: CHAR);
    VAR one: ARRAY 1 OF CHAR;
  BEGIN
    one[0] := ch;
    FileDescriptorOutput.Write(descriptor, SYSTEM.ADR(one), 1)
  END Char;

  (* The characters of s up to its 0X (all of it if it has none), without
     the 0X, in one write. *)
  PROCEDURE String*(descriptor: SYSTEM.INT32; s: ARRAY OF CHAR);
    VAR length: LONGINT;
  BEGIN
    length := 0;
    WHILE (length < LEN(s)) & (s[length] # 0X) DO INC(length) END;
    IF length > 0 THEN FileDescriptorOutput.Write(descriptor, SYSTEM.ADR(s), SYSTEM.VAL(SYSTEM.ADDRESS, length)) END
  END String;

  PROCEDURE Ln*(descriptor: SYSTEM.INT32);
  BEGIN
    Char(descriptor, newline)
  END Ln;

  (* count copies of ch, nothing if count is not positive *)
  PROCEDURE Repeated(descriptor: SYSTEM.INT32; ch: CHAR; count: HUGEINT);
    VAR chars: ARRAY fillChunk OF CHAR; k: LONGINT;
  BEGIN
    FOR k := 0 TO fillChunk - 1 DO chars[k] := ch END;
    WHILE count > fillChunk DO
      FileDescriptorOutput.Write(descriptor, SYSTEM.ADR(chars), fillChunk);
      DEC(count, fillChunk)
    END;
    IF count > 0 THEN FileDescriptorOutput.Write(descriptor, SYSTEM.ADR(chars), SYSTEM.VAL(SYSTEM.ADDRESS, count)) END
  END Repeated;

  (* text, right-aligned in a field of n characters: blanks first if it
     takes fewer *)
  PROCEDURE Field(descriptor: SYSTEM.INT32; VAR text: ARRAY OF CHAR; n: HUGEINT);
  BEGIN
    Repeated(descriptor, " ", n - FormattedText.Length(text));
    String(descriptor, text)
  END Field;

  (* x in decimal, right-aligned in a field n characters wide: padded with
     blanks on the left if it takes fewer, written whole if it takes more.
     No plus sign. A negative n is taken as 0. *)
  PROCEDURE Int*(descriptor: SYSTEM.INT32; x, n: HUGEINT);
    VAR text: ARRAY FormattedText.maxText OF CHAR;
  BEGIN
    FormattedText.Int(x, text);
    Field(descriptor, text, n)
  END Int;

  (* x as hexadecimal digits, upper case: as many as x needs, its 64 bits
     read as unsigned (all 16 if x is negative), with zeros before them to
     make n if they are fewer; an n that is not positive is taken as 8 *)
  PROCEDURE HexDigits*(descriptor: SYSTEM.INT32; x, n: HUGEINT);
    VAR text: ARRAY FormattedText.maxText OF CHAR;
  BEGIN
    FormattedText.HexDigits(x, text);
    IF n <= 0 THEN n := 8 END;
    Repeated(descriptor, "0", n - FormattedText.Length(text));
    String(descriptor, text)
  END HexDigits;

  (* a blank, then i's low 32 bits as eight hexadecimal digits, upper case *)
  PROCEDURE Hex*(descriptor: SYSTEM.INT32; i: HUGEINT);
  BEGIN
    Char(descriptor, " ");
    HexDigits(descriptor, i MOD 100000000H, 8)
  END Hex;

  (* x's 64 bits read as an unsigned integer, in decimal, right-aligned in
     a field n characters wide, as Int *)
  PROCEDURE Card*(descriptor: SYSTEM.INT32; x, n: HUGEINT);
    VAR text: ARRAY FormattedText.maxText OF CHAR;
  BEGIN
    FormattedText.Card(x, text);
    Field(descriptor, text, n)
  END Card;

  (* x's 64 bits read as an unsigned integer, in hexadecimal digits, upper
     case: at least n of them (n is taken to be within 1..16), as many as
     the value needs if that is more *)
  PROCEDURE CardHex*(descriptor: SYSTEM.INT32; x, n: HUGEINT);
    VAR text: ARRAY FormattedText.maxText OF CHAR;
  BEGIN
    FormattedText.CardHex(x, n, text);
    String(descriptor, text)
  END CardHex;

  (* 10^e for e >= 0, by repeated squaring - exact up to 10^22 *)
  PROCEDURE Ten*(e: INTEGER): LONGREAL;
  BEGIN
    RETURN FormattedText.Ten(e)
  END Ten;

  (* x in exponential form (d.dddE+dd), right-aligned in a field of n
     characters: as many digits as fit, from 2 to 9, at least 6 generated
     to drop trailing zeros from. A plus sign of the mantissa is not
     written. *)
  PROCEDURE Real*(descriptor: SYSTEM.INT32; x: REAL; n: INTEGER);
    VAR text: ARRAY FormattedText.maxText OF CHAR;
  BEGIN
    FormattedText.Real(x, n, text);
    Field(descriptor, text, n)
  END Real;

  (* The same for a LONGREAL, with D and a three-digit exponent, and up to
     17 digits. *)
  PROCEDURE LongReal*(descriptor: SYSTEM.INT32; x: LONGREAL; n: INTEGER);
    VAR text: ARRAY FormattedText.maxText OF CHAR;
  BEGIN
    FormattedText.LongReal(x, n, text);
    Field(descriptor, text, n)
  END LongReal;

END FormattedOutput.
