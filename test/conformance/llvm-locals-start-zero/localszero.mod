MODULE localszero;
(* Every local starts at zero (Phase 11 D16), however the VAX back end
   decides which of them its entry clears (PLAN.md, "Ongoing
   implementation enhancements", 21, candidate H): each test is called
   after Dirty, which leaves the stack below it nonzero, and prints locals
   read before every path assigns them, which must be 0 (or FALSE, 0X,
   NIL), beside locals surely assigned first. *)
IMPORT SYSTEM, Out;

TYPE Action = PROCEDURE (n: INTEGER);

VAR on, off: BOOLEAN; zero, three: INTEGER;

PROCEDURE Dirty;
  VAR a: ARRAY 256 OF LONGINT; i: INTEGER;
BEGIN
  FOR i := 0 TO LEN(a) - 1 DO a[i] := -1 END;
  IF a[17] # -1 THEN Out.String("Dirty"); Out.Ln END
END Dirty;

PROCEDURE Show(name: ARRAY OF CHAR; x: LONGINT);
BEGIN
  Out.String(name); Out.String(" "); Out.Int(x, 0); Out.Ln
END Show;

PROCEDURE ShowVar(VAR x: INTEGER);
BEGIN
  Show("var actual", x); x := 5
END ShowVar;

PROCEDURE Print(n: INTEGER);
BEGIN
  Show("action", n)
END Print;

(* IF without ELSE; IF whose ELSIF does not assign; IF where every branch does *)
PROCEDURE Ifs;
  VAR x, y, z: INTEGER;
BEGIN
  IF off THEN x := 1 END;
  IF off THEN y := 1 ELSIF on THEN ELSE y := 2 END;
  IF on THEN z := 3 ELSE z := 4 END;
  Show("if no else", x); Show("if elsif", y); Show("if all", z)
END Ifs;

(* CASE whose ELSE does not assign; CASE where every branch does *)
PROCEDURE Cases;
  VAR x, y: INTEGER;
BEGIN
  CASE three OF 1: x := 1 | 2: x := 2 ELSE END;
  CASE three OF 1: y := 1 | 3: y := 3 ELSE y := 9 END;
  Show("case else", x); Show("case all", y)
END Cases;

(* WHILE, LOOP and FOR that do not run their bodies; REPEAT, which does *)
PROCEDURE Loops;
  VAR w, l, f, i, r, k: INTEGER;
BEGIN
  WHILE off DO w := 1 END;
  LOOP IF on THEN EXIT END; l := 1 END;
  FOR i := 1 TO zero DO f := 1 END;
  REPEAT Show("repeat before", r); r := 7; INC(k) UNTIL k = 2;
  Show("while", w); Show("loop", l); Show("for body", f); Show("for variable", i); Show("repeat", r)
END Loops;

(* read in its own assignment; read in the target's index *)
PROCEDURE SelfReads;
  VAR x, k: INTEGER; a: ARRAY 4 OF INTEGER;
BEGIN
  x := x + 1; a[k] := 8;
  Show("self", x); Show("index", a[0])
END SelfReads;

(* a VAR actual, SYSTEM.ADR, SYSTEM.GET *)
PROCEDURE Addresses;
  VAR v, x, y: INTEGER; address: SYSTEM.ADDRESS;
BEGIN
  ShowVar(v); Show("var after", v);
  address := SYSTEM.ADR(x); SYSTEM.GET(address, y);
  Show("adr", y); x := 6; SYSTEM.GET(address, y); Show("get", y)
END Addresses;

(* a procedure value, a pointer, a BOOLEAN and a CHAR beside one surely assigned *)
PROCEDURE Kinds;
  VAR p: Action; ok: BOOLEAN; c, d: CHAR; q: POINTER TO RECORD n: INTEGER END; h: HUGEINT; r: LONGREAL;
BEGIN
  d := "d";
  IF p = NIL THEN Show("procedure NIL", 1) ELSE p(2) END;
  IF q = NIL THEN Show("pointer NIL", 1) END;
  IF ~ok THEN Show("boolean FALSE", 1) END;
  Show("char", ORD(c)); Show("assigned char", ORD(d));
  Show("hugeint", SHORT(h)); Show("longreal", ENTIER(r));
  p := Print; p(3)
END Kinds;

(* a variable initializer reading one not yet assigned *)
PROCEDURE Initializers;
  VAR x: INTEGER; y: INTEGER := x + 2;
BEGIN
  Show("initializer", y)
END Initializers;

(* a local read by a nested procedure before its own procedure assigns it *)
PROCEDURE Outer;
  VAR x, y: INTEGER;
  PROCEDURE Inner;
  BEGIN
    Show("nested", x); y := 4
  END Inner;
BEGIN
  Inner; x := 1; Show("outer", y)
END Outer;

(* RETURN on one path: the other assigns before reading *)
PROCEDURE Returns(early: BOOLEAN): INTEGER;
  VAR x: INTEGER;
BEGIN
  IF early THEN RETURN -1 END;
  x := 10;
  RETURN x
END Returns;

(* more scalar locals than the analysis follows (32): the last ones read first *)
PROCEDURE Many;
  VAR a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, b0, b1, b2, b3, b4, b5, b6, b7, b8, b9,
      c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, d0, d1, d2, d3, d4, d5, d6, d7, d8, d9: INTEGER;
BEGIN
  Show("many d9", d9); Show("many a0", a0);
  a0 := 1; a1 := 1; a2 := 1; a3 := 1; a4 := 1; a5 := 1; a6 := 1; a7 := 1; a8 := 1; a9 := 1;
  b0 := 1; b1 := 1; b2 := 1; b3 := 1; b4 := 1; b5 := 1; b6 := 1; b7 := 1; b8 := 1; b9 := 1;
  c0 := 1; c1 := 1; c2 := 1; c3 := 1; c4 := 1; c5 := 1; c6 := 1; c7 := 1; c8 := 1; c9 := 1;
  d0 := 1; d1 := 1; d2 := 1; d3 := 1; d4 := 1; d5 := 1; d6 := 1; d7 := 1; d8 := 1;
  Show("many sum", a0 + a9 + b0 + b9 + c0 + c9 + d0 + d8 + d9)
END Many;

BEGIN
  on := TRUE; off := FALSE; zero := 0; three := 3;
  Dirty; Ifs;
  Dirty; Cases;
  Dirty; Loops;
  Dirty; SelfReads;
  Dirty; Addresses;
  Dirty; Kinds;
  Dirty; Initializers;
  Dirty; Outer;
  Dirty; Show("return", Returns(TRUE)); Dirty; Show("no return", Returns(FALSE));
  Dirty; Many
END localszero.
