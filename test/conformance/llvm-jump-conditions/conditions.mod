MODULE conditions;
(* IN, ODD, IS and HUGEINT relations used as conditions (IF, IF ~, WHILE,
   REPEAT, & and OR, ASSERT) and as values: each line must say the same
   both ways. The VAX back end branches on them directly (PLAN.md,
   "Ongoing implementation enhancements", 21, candidate G). *)
IMPORT Out, SYSTEM;

TYPE
  Base = RECORD k: INTEGER END;
  Derived = RECORD (Base) m: INTEGER END;
  Other = RECORD (Base) n: INTEGER END;
  BasePointer = POINTER TO Base;
  DerivedPointer = POINTER TO Derived;

VAR
  s: SET; w: SYSTEM.SET64;
  i, n: INTEGER; li: LONGINT; si: SHORTINT; ch: CHAR;
  h, g: HUGEINT; c, d: SYSTEM.CARD64;
  p: BasePointer; q: DerivedPointer; o: POINTER TO Other;
  b: BOOLEAN;
  values: ARRAY 12 OF HUGEINT;
  ints: ARRAY 10 OF INTEGER;

PROCEDURE Show(name: ARRAY OF CHAR; x, y: BOOLEAN);
BEGIN
  Out.String(name);
  IF x THEN Out.String(" T") ELSE Out.String(" F") END;
  IF x # y THEN Out.String(" MISMATCH") END;
  Out.Ln
END Show;

PROCEDURE Cond(x: BOOLEAN): BOOLEAN;
BEGIN RETURN x
END Cond;

PROCEDURE InSet(x: INTEGER; t: SET; name: ARRAY OF CHAR);
VAR r, r2: BOOLEAN;
BEGIN
  r := x IN t;
  IF x IN t THEN r2 := TRUE ELSE r2 := FALSE END;
  Show(name, r, r2);
  IF ~(x IN t) THEN r2 := FALSE ELSE r2 := TRUE END;
  Show(name, r, r2);
  r2 := FALSE; IF (x IN t) OR FALSE THEN r2 := TRUE END;
  Show(name, r, r2)
END InSet;

PROCEDURE InSet64(x: LONGINT; t: SYSTEM.SET64; name: ARRAY OF CHAR);
VAR r, r2: BOOLEAN;
BEGIN
  r := x IN t;
  IF x IN t THEN r2 := TRUE ELSE r2 := FALSE END;
  Show(name, r, r2);
  IF ~(x IN t) THEN r2 := FALSE ELSE r2 := TRUE END;
  Show(name, r, r2)
END InSet64;

PROCEDURE InHuge(x: HUGEINT; t: SYSTEM.SET64; name: ARRAY OF CHAR);
VAR r, r2: BOOLEAN;
BEGIN
  r := x IN t;
  IF x IN t THEN r2 := TRUE ELSE r2 := FALSE END;
  Show(name, r, r2);
  IF ~(x IN t) THEN r2 := FALSE ELSE r2 := TRUE END;
  Show(name, r, r2)
END InHuge;

PROCEDURE Odd(x: HUGEINT; name: ARRAY OF CHAR);
VAR r, r2: BOOLEAN; y: HUGEINT;
BEGIN
  y := x;
  r := ODD(y);
  IF ODD(y) THEN r2 := TRUE ELSE r2 := FALSE END;
  Show(name, r, r2);
  IF ~ODD(y) THEN r2 := FALSE ELSE r2 := TRUE END;
  Show(name, r, r2);
  IF ODD(y + 1) THEN r2 := FALSE ELSE r2 := TRUE END;
  Show(name, r, r2)
END Odd;

PROCEDURE Relations(x, y: HUGEINT);
VAR r: BOOLEAN;
BEGIN
  Out.String("relations "); Out.Int(x, 0); Out.Char(" "); Out.Int(y, 0); Out.Ln;
  r := x = y; Show("  =", r, Cond(x = y));
  IF x = y THEN r := TRUE ELSE r := FALSE END; Show("  =", r, x = y);
  IF ~(x = y) THEN r := FALSE ELSE r := TRUE END; Show("  =", r, x = y);
  IF x # y THEN r := TRUE ELSE r := FALSE END; Show("  #", r, x # y);
  IF ~(x # y) THEN r := FALSE ELSE r := TRUE END; Show("  #", r, x # y);
  IF x < y THEN r := TRUE ELSE r := FALSE END; Show("  <", r, x < y);
  IF ~(x < y) THEN r := FALSE ELSE r := TRUE END; Show("  <", r, x < y);
  IF x <= y THEN r := TRUE ELSE r := FALSE END; Show("  <=", r, x <= y);
  IF ~(x <= y) THEN r := FALSE ELSE r := TRUE END; Show("  <=", r, x <= y);
  IF x > y THEN r := TRUE ELSE r := FALSE END; Show("  >", r, x > y);
  IF ~(x > y) THEN r := FALSE ELSE r := TRUE END; Show("  >", r, x > y);
  IF x >= y THEN r := TRUE ELSE r := FALSE END; Show("  >=", r, x >= y);
  IF ~(x >= y) THEN r := FALSE ELSE r := TRUE END; Show("  >=", r, x >= y)
END Relations;

PROCEDURE CardRelations(x, y: SYSTEM.CARD64);
VAR r: BOOLEAN;
BEGIN
  Out.String("card relations "); Out.CardHex(x, 0); Out.Char(" "); Out.CardHex(y, 0); Out.Ln;
  IF x = y THEN r := TRUE ELSE r := FALSE END; Show("  =", r, x = y);
  IF x # y THEN r := TRUE ELSE r := FALSE END; Show("  #", r, x # y);
  IF x < y THEN r := TRUE ELSE r := FALSE END; Show("  <", r, x < y);
  IF ~(x < y) THEN r := FALSE ELSE r := TRUE END; Show("  <", r, x < y);
  IF x <= y THEN r := TRUE ELSE r := FALSE END; Show("  <=", r, x <= y);
  IF x > y THEN r := TRUE ELSE r := FALSE END; Show("  >", r, x > y);
  IF ~(x > y) THEN r := FALSE ELSE r := TRUE END; Show("  >", r, x > y);
  IF x >= y THEN r := TRUE ELSE r := FALSE END; Show("  >=", r, x >= y)
END CardRelations;

PROCEDURE TypeTests(x: BasePointer; name: ARRAY OF CHAR);
VAR r, r2: BOOLEAN;
BEGIN
  r := x IS DerivedPointer;
  IF x IS DerivedPointer THEN r2 := TRUE ELSE r2 := FALSE END;
  Show(name, r, r2);
  IF ~(x IS DerivedPointer) THEN r2 := FALSE ELSE r2 := TRUE END;
  Show(name, r, r2);
  r2 := FALSE; IF (x IS DerivedPointer) & (x.k = 7) THEN r2 := TRUE END;
  Show(name, r & (x.k = 7), r2)
END TypeTests;

PROCEDURE RecordTest(VAR x: Base; name: ARRAY OF CHAR);
VAR r, r2: BOOLEAN;
BEGIN
  r := x IS Derived;
  IF x IS Derived THEN r2 := TRUE ELSE r2 := FALSE END;
  Show(name, r, r2);
  IF ~(x IS Derived) THEN r2 := FALSE ELSE r2 := TRUE END;
  Show(name, r, r2)
END RecordTest;

PROCEDURE Loops;
VAR k, count: INTEGER; hk: HUGEINT;
BEGIN
  s := {1, 3, 5, 6, 7}; k := 5; count := 0;
  WHILE k IN s DO INC(count); INC(k) END;
  Out.String("while IN "); Out.Int(count, 0); Out.Ln;
  k := 0; count := 0;
  REPEAT INC(k); INC(count) UNTIL k IN s;
  Out.String("repeat IN "); Out.Int(k, 0); Out.Char(" "); Out.Int(count, 0); Out.Ln;
  k := 1; count := 0;
  WHILE ODD(k) DO INC(count); k := k + 2; IF k > 9 THEN INC(k) END END;
  Out.String("while ODD "); Out.Int(count, 0); Out.Ln;
  hk := 0; count := 0;
  WHILE hk < 10000000000 DO INC(count); hk := hk + 3000000000 END;
  Out.String("while HUGEINT < "); Out.Int(count, 0); Out.Ln;
  hk := -5; count := 0;
  REPEAT INC(count); INC(hk) UNTIL hk >= 0;
  Out.String("repeat HUGEINT >= "); Out.Int(count, 0); Out.Ln;
  count := 0;
  FOR k := 0 TO 9 DO
    IF ODD(ints[k]) & (k IN {2..7}) OR (values[k] > 0) THEN INC(count) END
  END;
  Out.String("for mixed "); Out.Int(count, 0); Out.Ln
END Loops;

BEGIN
  s := {0, 5, 31}; w := {0, 5, 31, 32, 40, 63};
  FOR i := -2 TO 33 DO
    IF (i < 2) OR (i > 29) OR (i = 5) OR (i = 6) THEN
      Out.String("IN "); Out.Int(i, 0); InSet(i, s, "")
    END
  END;
  InSet(0, s, "IN const 0"); InSet(5, s, "IN const 5"); InSet(6, s, "IN const 6");
  InSet(31, s, "IN const 31"); InSet(32, s, "IN const 32"); InSet(-1, s, "IN const -1");
  IF 5 IN s THEN Out.String("IN literal 5 T") ELSE Out.String("IN literal 5 F") END; Out.Ln;
  IF 6 IN s THEN Out.String("IN literal 6 T") ELSE Out.String("IN literal 6 F") END; Out.Ln;
  IF ~(31 IN s) THEN Out.String("IN literal ~31 T") ELSE Out.String("IN literal ~31 F") END; Out.Ln;
  i := 3; n := 4;
  IF i IN {1, 3} THEN Out.String("IN constant set T") ELSE Out.String("IN constant set F") END; Out.Ln;
  IF n IN {i} THEN Out.String("IN {i} T") ELSE Out.String("IN {i} F") END; Out.Ln;
  si := 5; ch := 5X;
  IF si IN s THEN Out.String("SHORTINT IN T") ELSE Out.String("SHORTINT IN F") END; Out.Ln;
  IF ORD(ch) IN s THEN Out.String("ORD IN T") ELSE Out.String("ORD IN F") END; Out.Ln;
  FOR li := -1 TO 65 DO
    IF (li < 2) OR (li > 29) & (li < 34) OR (li > 38) & (li < 42) OR (li > 61) OR (li = 5) THEN
      Out.String("IN64 "); Out.Int(li, 0); InSet64(li, w, "")
    END
  END;
  InSet64(32, w, "IN64 const 32"); InSet64(64, w, "IN64 const 64");
  IF 40 IN w THEN Out.String("IN64 literal 40 T") ELSE Out.String("IN64 literal 40 F") END; Out.Ln;
  IF 41 IN w THEN Out.String("IN64 literal 41 T") ELSE Out.String("IN64 literal 41 F") END; Out.Ln;
  IF 3 IN w THEN Out.String("IN64 literal 3 T") ELSE Out.String("IN64 literal 3 F") END; Out.Ln;
  InHuge(63, w, "IN huge 63"); InHuge(40, w, "IN huge 40"); InHuge(-1, w, "IN huge -1");
  InHuge(100000000000, w, "IN huge 1E11"); InHuge(4294967296 + 5, w, "IN huge 2^32+5");
  li := 63;
  IF li IN {0, 63} THEN Out.String("IN64 constant set T") ELSE Out.String("IN64 constant set F") END; Out.Ln;
  Odd(0, "ODD 0"); Odd(1, "ODD 1"); Odd(-1, "ODD -1"); Odd(-2, "ODD -2");
  Odd(4294967297, "ODD 2^32+1"); Odd(4294967296, "ODD 2^32");
  si := -3; i := 6; li := 7; h := 8; g := -9;
  IF ODD(si) THEN Out.String("ODD si T") ELSE Out.String("ODD si F") END; Out.Ln;
  IF ODD(i) THEN Out.String("ODD i T") ELSE Out.String("ODD i F") END; Out.Ln;
  IF ~ODD(li) THEN Out.String("~ODD li T") ELSE Out.String("~ODD li F") END; Out.Ln;
  IF ODD(h) THEN Out.String("ODD h T") ELSE Out.String("ODD h F") END; Out.Ln;
  IF ODD(g) THEN Out.String("ODD g T") ELSE Out.String("ODD g F") END; Out.Ln;
  IF ODD(ORD(ch)) THEN Out.String("ODD ORD T") ELSE Out.String("ODD ORD F") END; Out.Ln;
  FOR i := 0 TO 9 DO ints[i] := i * 3; values[i] := i - 5 END;
  IF ODD(ints[3]) THEN Out.String("ODD ints[3] T") ELSE Out.String("ODD ints[3] F") END; Out.Ln;
  IF ODD(values[2]) THEN Out.String("ODD values[2] T") ELSE Out.String("ODD values[2] F") END; Out.Ln;
  Relations(1, 2); Relations(2, 1); Relations(3, 3);
  Relations(-1, 1); Relations(1, -1);
  Relations(4294967296, 4294967295); Relations(4294967295, 4294967296);
  Relations(-4294967296, -4294967295);
  Relations(10000000000, 10000000000);
  Relations(10000000001, 10000000000);
  Relations(MIN(HUGEINT), MAX(HUGEINT));
  c := SYSTEM.VAL(SYSTEM.CARD64, -1); d := 1;
  CardRelations(c, d); CardRelations(d, c); CardRelations(c, c);
  c := 100000000000; d := 99999999999 + 1;
  CardRelations(c, d); d := 4294967295; CardRelations(c, d); CardRelations(d, c);
  h := 5;
  IF h = 5 THEN Out.String("h = 5 T") ELSE Out.String("h = 5 F") END; Out.Ln;
  IF h # 5 THEN Out.String("h # 5 T") ELSE Out.String("h # 5 F") END; Out.Ln;
  IF (h > 4) & (h < 6) THEN Out.String("4 < h < 6 T") ELSE Out.String("4 < h < 6 F") END; Out.Ln;
  IF (h < 4) OR (h > 6) THEN Out.String("h outside T") ELSE Out.String("h outside F") END; Out.Ln;
  ASSERT(h >= 5); ASSERT(5 IN s); ASSERT(ODD(li)); ASSERT(~ODD(h + 1));
  NEW(p); p.k := 7; NEW(q); q.k := 7; NEW(o); o.k := 7;
  TypeTests(p, "IS base"); TypeTests(q, "IS derived"); TypeTests(o, "IS other");
  q.k := 8; TypeTests(q, "IS derived k=8");
  RecordTest(p^, "IS record base"); RecordTest(q^, "IS record derived");
  RecordTest(o^, "IS record other");
  p := q; ASSERT(p IS DerivedPointer);
  b := p IS DerivedPointer; Show("IS b", b, TRUE);
  Loops;
  Out.String("done"); Out.Ln
END conditions.
