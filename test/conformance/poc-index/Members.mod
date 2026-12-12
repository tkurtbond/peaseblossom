MODULE Members;
  IMPORT Lib;
  TYPE
    Node = POINTER TO NodeDesc;
    NodeDesc = RECORD (Lib.NodeDesc) next: Node; pos: RECORD x, y: INTEGER END END;
    List* = POINTER TO RECORD head-: Node END;
    Pt = RECORD x, y: INTEGER END;
  CONST origin = Pt{x := 0, y := 1};
  VAR n: Node; l: List; v: Lib.Node; p: Pt;

  PROCEDURE ^ (m: Node) Size(): INTEGER;

  PROCEDURE (m: Node) Size(): INTEGER;
  BEGIN
    IF m.next = NIL THEN RETURN 1 ELSE RETURN 1 + m.next.Size() END
  END Size;

  PROCEDURE (m: Node) Show*;
  BEGIN m.Show^; m.pos.x := m.value
  END Show;

  PROCEDURE Local;
    TYPE R = RECORD a: INTEGER END;
    VAR r: R;
  BEGIN r.a := 1
  END Local;

  PROCEDURE Leaves;
    TYPE Leaf = POINTER TO RECORD (NodeDesc) END;
    PROCEDURE (m: Leaf) Size(): INTEGER;
    BEGIN RETURN 0
    END Size;
    PROCEDURE (m: Leaf) Show*;
    END Show;
  END Leaves;

BEGIN
  NEW(n); n.value := n.Size(); l.head := n; v.Show; Lib.global.f := 2; p := origin
END Members.
