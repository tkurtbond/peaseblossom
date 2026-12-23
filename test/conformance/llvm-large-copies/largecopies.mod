MODULE largecopies;
  (* PLAN.md, implementation enhancement 30: arrays and records of more
     than 16 bytes are copied by memmove, and passed to a value parameter by
     address, the procedure making the copy. What a program sees is what it
     saw when they were LLVM values: the values below. test.sh also looks
     for a large value in the .ll. *)
  IMPORT CopyLib, Out;

  TYPE
    Pair = RECORD a, b: SHORTINT END;             (* small: still a value *)
    Longs = ARRAY 1000 OF LONGINT;
    BasePtr = POINTER TO CopyLib.Base;
    ExtendedPtr = POINTER TO CopyLib.Extended;
    Node = POINTER TO RECORD line: CopyLib.Line; next: Node END;

  VAR
    a, b: CopyLib.Line; table: CopyLib.Table; ext: CopyLib.Extended; base: CopyLib.Base;
    longs: Longs; matrix: ARRAY 3 OF Longs; pair, pair2: Pair; node: Node; bp: BasePtr; ep: ExtendedPtr;
    show: CopyLib.Show; i: INTEGER; initialized: CopyLib.Base := CopyLib.origin;

  PROCEDURE Sum(v: Longs): LONGINT;
    VAR i: INTEGER; sum: LONGINT;
  BEGIN
    sum := 0;
    FOR i := 0 TO 999 DO sum := sum + v[i]; v[i] := 0 END;
    RETURN sum
  END Sum;

  PROCEDURE Swap(p: Pair; VAR q: Pair);
  BEGIN q.a := p.b; q.b := p.a
  END Swap;

  (* the copy is made on entry, so changing the actual later is not seen *)
  PROCEDURE Aliased(line: CopyLib.Line; VAR actual: CopyLib.Line);
  BEGIN
    actual[0] := "X"; Out.String(line); Out.Char(" "); Out.String(actual); Out.Ln
  END Aliased;

  (* a value parameter used by a nested procedure, and passed on *)
  PROCEDURE Outer(line: CopyLib.Line);
    PROCEDURE Inner(own: CopyLib.Line);
    BEGIN own[0] := "I"; line[1] := "O"; Out.String(own); Out.Char(" "); Out.String(line); Out.Ln
    END Inner;
  BEGIN
    Inner(line); CopyLib.ShowLine(line, 9)
  END Outer;

  PROCEDURE FromVar(VAR b: CopyLib.Base);
    VAR local: CopyLib.Base;
  BEGIN
    local := b; CopyLib.ShowBase(local); CopyLib.ShowBase(b);
    IF b IS CopyLib.Extended THEN CopyLib.ShowBase(b(CopyLib.Extended)) END;
    WITH b: CopyLib.Extended DO ext := b; Out.Int(ext.more[49], 0); Out.Ln END
  END FromVar;

  (* a recursive one: each call has its own copy *)
  PROCEDURE Count(line: CopyLib.Line; depth: INTEGER);
  BEGIN
    line[depth] := CHR(ORD("0") + depth);
    IF depth < 3 THEN Count(line, depth + 1) END;
    Out.String(line); Out.Char(" ")
  END Count;

BEGIN
  (* assignment *)
  a := "first"; a[4095] := "z"; b := a; a[0] := "F";
  Out.String(a); Out.Char(" "); Out.String(b); Out.Char(b[4095]); Out.Ln;
  b := b; Out.String(b); Out.Ln;
  FOR i := 0 TO 999 DO longs[i] := i END;
  matrix[1] := longs; matrix[2] := matrix[1]; longs[999] := 0;
  Out.Int(matrix[2][999], 0); Out.Char(" "); Out.Int(matrix[0][999], 0); Out.Ln;
  ext.n := 5; ext.text := "extended"; FOR i := 0 TO 49 DO ext.more[i] := i END;
  base := ext; CopyLib.ShowBase(base);
  table[2] := base; table[0] := table[2]; CopyLib.ShowBase(table[0]);
  NEW(node); node.line := b; NEW(node.next); node.next^ := node^;
  Out.String(node.next.line);
  IF node.next.next = node.next THEN Out.String(" linked") END;
  Out.Ln;
  CopyLib.line := node.line; Out.String(CopyLib.line); Out.Ln;
  CopyLib.ShowBase(initialized);

  (* value parameters: every kind of actual *)
  CopyLib.ShowLine(a, 1); CopyLib.ShowLine(a, 2);
  IF a[4095] = "z" THEN Out.String("unchanged"); Out.Ln END;
  CopyLib.ShowLine("a literal", 3); CopyLib.ShowLine("", 4); CopyLib.ShowLine("c", 5);
  CopyLib.ShowLine(CopyLib.greeting, 6); CopyLib.ShowLine(node.next.line, 7); CopyLib.ShowLine(CopyLib.line, 8);
  CopyLib.ShowBase(CopyLib.origin); CopyLib.ShowBase(CopyLib.origin);
  CopyLib.ShowBase(CopyLib.Base{n := 3, text := "literal"});
  CopyLib.ShowBase(ext); CopyLib.ShowBase(ext);
  NEW(ep); ep^ := ext; bp := ep;
  CopyLib.ShowBase(bp^); CopyLib.ShowBase(bp(ExtendedPtr)^);
  Out.Int(Sum(matrix[2]), 0); Out.Char(" "); Out.Int(Sum(matrix[2]), 0); Out.Ln;
  show := CopyLib.ShowLine; show(a, 10); show("through a variable", 11);
  base.Take(ext); CopyLib.ShowBase(base); CopyLib.ShowBase(ext);
  Aliased(b, b); Outer(a);
  ep.n := 6; FromVar(ep^);
  Count("....", 0); Out.Ln;

  (* a literal that uses its own target, made before it is assigned *)
  base := CopyLib.Base{n := base.n + 1, text := base.text}; CopyLib.ShowBase(base);

  pair.a := 1; pair.b := 2; pair2 := pair; Swap(pair2, pair);
  Out.Int(pair.a, 0); Out.Int(pair.b, 0); Out.Ln
END largecopies.
