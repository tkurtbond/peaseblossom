MODULE longworddivmod;
  IMPORT SYSTEM, Out;
  VAR values: ARRAY 14 OF LONGINT; cards: ARRAY 7 OF SYSTEM.CARD32;
    i: INTEGER; x, y: LONGINT; c, d: SYSTEM.CARD32;

  PROCEDURE Signed(x: LONGINT);
    VAR y: LONGINT;
  BEGIN
    Out.Int(x, 0);
    Out.Char(" "); Out.Int(x DIV 1, 0); Out.Char(" "); Out.Int(x MOD 1, 0);
    Out.Char(" "); Out.Int(x DIV 2, 0); Out.Char(" "); Out.Int(x MOD 2, 0);
    Out.Char(" "); Out.Int(x DIV 16, 0); Out.Char(" "); Out.Int(x MOD 16, 0);
    Out.Char(" "); Out.Int(x DIV 1024, 0); Out.Char(" "); Out.Int(x MOD 1024, 0);
    Out.Char(" "); Out.Int(x DIV 40000000H, 0); Out.Char(" "); Out.Int(x MOD 40000000H, 0);
    y := x; y := y DIV 8; Out.Char(" "); Out.Int(y, 0);
    y := x; y := y MOD 8; Out.Char(" "); Out.Int(y, 0);
    Out.Ln
  END Signed;

  PROCEDURE Unsigned(c: SYSTEM.CARD32);
    VAR d: SYSTEM.CARD32;
  BEGIN
    Out.Card(c, 0);
    Out.Char(" "); Out.Card(c DIV 1, 0); Out.Char(" "); Out.Card(c MOD 1, 0);
    Out.Char(" "); Out.Card(c DIV 2, 0); Out.Char(" "); Out.Card(c MOD 2, 0);
    Out.Char(" "); Out.Card(c DIV 16, 0); Out.Char(" "); Out.Card(c MOD 16, 0);
    Out.Char(" "); Out.Card(c DIV 80000000H, 0); Out.Char(" "); Out.Card(c MOD 80000000H, 0);
    d := c; d := d DIV 8; Out.Char(" "); Out.Card(d, 0);
    d := c; d := d MOD 8; Out.Char(" "); Out.Card(d, 0);
    Out.Ln
  END Unsigned;

BEGIN
  values[0] := 0; values[1] := 1; values[2] := -1; values[3] := 7; values[4] := -7;
  values[5] := 8; values[6] := -8; values[7] := 15; values[8] := -15; values[9] := 16;
  values[10] := -17; values[11] := 2147483647; values[12] := -2147483648; values[13] := -1073741825;
  FOR i := 0 TO 13 DO Signed(values[i]) END;
  cards[0] := 0; cards[1] := 1; cards[2] := 7; cards[3] := 8; cards[4] := 7FFFFFFFH;
  cards[5] := 80000000H; cards[6] := 0FFFFFFFFH;
  FOR i := 0 TO 6 DO Unsigned(cards[i]) END;
  x := -100; y := x DIV 4; Out.Int(y, 0); Out.Char(" "); y := x MOD 64; Out.Int(y, 0); Out.Ln
END longworddivmod.
