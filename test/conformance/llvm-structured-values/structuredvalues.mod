MODULE structuredvalues;
  (* PLAN.md, bug 53: a named string constant passed for a small character
     array, and a guarded VAR record parameter used as a value - both were
     refused with "cannot lower this yet". Small is at most 16 bytes, passed
     as an LLVM value; the large ones go by address. *)
  IMPORT ValueLib, Out;

  CONST
    named = "abc"; full = "1234567"; empty = ""; one = "x";

  TYPE
    Large = ARRAY 40 OF CHAR;
    Base = RECORD n: INTEGER; text: Large END;          (* large *)
    Middle = RECORD (Base) m: INTEGER END;
    Top = RECORD (Middle) t: INTEGER END;
    Holder = RECORD c: ValueLib.Circle; m: Middle END;
    Show = PROCEDURE (s: ValueLib.Name);

  VAR circle: ValueLib.Circle; top: Top; show: Show;

  PROCEDURE Value(s: ValueLib.Name);
  BEGIN
    Out.String(s); Out.Char("|"); Out.Int(ORD(s[7]), 0); s[0] := "#"; Out.Ln
  END Value;

  PROCEDURE ReadOnly(s-: ValueLib.Name; after: INTEGER);
  BEGIN
    Out.String(s); Out.Char("|"); Out.Int(after, 0); Out.Ln
  END ReadOnly;

  PROCEDURE LargeValue(s: Large); BEGIN Out.String(s); Out.Ln END LargeValue;
  PROCEDURE LargeReadOnly(s-: Large); BEGIN Out.String(s); Out.Ln END LargeReadOnly;

  PROCEDURE ShowShape(s: ValueLib.Shape); BEGIN Out.Int(s.id, 0); Out.Ln; s.id := 0 END ShowShape;
  PROCEDURE ShowCircle(c: ValueLib.Circle);
  BEGIN Out.Int(c.id, 0); Out.Char(" "); Out.Int(c.radius, 0); Out.Ln; c.radius := 0
  END ShowCircle;
  PROCEDURE ReadCircle(c-: ValueLib.Circle);
  BEGIN Out.Int(c.id, 0); Out.Char(" "); Out.Int(c.radius, 0); Out.Ln
  END ReadCircle;

  PROCEDURE ShowBase(b: Base); BEGIN Out.Int(b.n, 0); Out.Char(" "); Out.String(b.text); Out.Ln; b.n := 0 END ShowBase;
  PROCEDURE ShowMiddle(m: Middle); BEGIN Out.Int(m.n, 0); Out.Char(" "); Out.Int(m.m, 0); Out.Ln; m.m := 0 END ShowMiddle;
  PROCEDURE ReadMiddle(m-: Middle); BEGIN Out.Int(m.n, 0); Out.Char(" "); Out.Int(m.m, 0); Out.Ln END ReadMiddle;

  (* s is a Circle: small records *)
  PROCEDURE Small(VAR s: ValueLib.Shape);
    VAR c: ValueLib.Circle; shape: ValueLib.Shape; h: Holder; a: ARRAY 2 OF ValueLib.Circle;
  BEGIN
    c := s(ValueLib.Circle); ShowCircle(c);
    shape := s(ValueLib.Circle); ShowShape(shape);
    ShowCircle(s(ValueLib.Circle)); ReadCircle(s(ValueLib.Circle)); ShowShape(s(ValueLib.Circle));
    h.c := s(ValueLib.Circle); a[1] := s(ValueLib.Circle); a[0] := a[1];
    ShowCircle(h.c); ShowCircle(a[0]);
    ShowCircle(s(ValueLib.Circle))
  END Small;

  (* b is a Top: large records, its base types as targets *)
  PROCEDURE Big(VAR b: Base);
    VAR m: Middle; base: Base; t: Top; h: Holder;

    PROCEDURE Nested; (* b through a hidden parameter *)
    BEGIN m := b(Top); ShowMiddle(b(Middle))
    END Nested;

  BEGIN
    m := b(Middle); ShowMiddle(m);
    t := b(Top); Out.Int(t.t, 0); Out.Ln;
    base := b(Top); ShowBase(base);
    ShowMiddle(b(Middle)); ShowMiddle(b(Top)); ReadMiddle(b(Top)); ShowBase(b(Middle));
    h.m := b(Middle); ShowMiddle(h.m);
    b.n := 30; Nested; ShowMiddle(m)
  END Big;

BEGIN
  Value(named); Value(named); Value(full); Value(empty); Value(one); Value("lit"); Value("");
  Value(ValueLib.imported);
  ReadOnly(named, 1); ReadOnly(empty, 2); ReadOnly(one, 3); ReadOnly(ValueLib.imported, 4); ReadOnly("lit", 5);
  LargeValue(named); LargeReadOnly(named); LargeValue(ValueLib.imported);
  show := Value; show(named);
  circle.id := 1; circle.radius := 2; Small(circle);
  top.n := 10; top.m := 11; top.t := 12; top.text := named; Big(top)
END structuredvalues.
