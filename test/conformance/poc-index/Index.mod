MODULE Index;
  IMPORT L := Lib, SYSTEM;
  CONST Max* = 10;
  TYPE
    Shape* = POINTER TO ShapeDesc;
    ShapeDesc* = RECORD x-: INTEGER END;
    Circle = POINTER TO CircleDesc;
    CircleDesc = RECORD (ShapeDesc) r: INTEGER END;
  VAR total-: INTEGER; s: Shape; n: L.Node;

  PROCEDURE ^ Later(k: INTEGER);
  PROCEDURE ^ (sh: Shape) Area*(): INTEGER;

  PROCEDURE (sh: Shape) Area*(): INTEGER;
  BEGIN RETURN 0
  END Area;

  PROCEDURE Twice(n: INTEGER; VAR out: INTEGER);
    VAR k: INTEGER;
    PROCEDURE Inner(): INTEGER;
    BEGIN RETURN n
    END Inner;
  BEGIN
    k := Inner(); out := 2 * k + Max
  END Twice;

  PROCEDURE Show(sh: Shape): INTEGER;
  BEGIN
    WITH sh: Circle DO RETURN sh.r
    ELSE RETURN sh.x
    END
  END Show;

  PROCEDURE Later(k: INTEGER);
  BEGIN total := k + L.count
  END Later;

BEGIN
  Twice(total, total); Later(Show(s)); L.Add(n);
  IF SYSTEM.ADR(total) # 0 THEN INC(total) END
END Index.
