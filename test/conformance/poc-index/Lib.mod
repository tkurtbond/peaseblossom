MODULE Lib;
  TYPE
    Node* = POINTER TO NodeDesc;
    NodeDesc* = RECORD value*: INTEGER END;
  VAR count*: INTEGER; global*: RECORD f*: INTEGER END;

  PROCEDURE Add*(n: Node);
  BEGIN INC(count)
  END Add;

  PROCEDURE (n: Node) Show*;
  END Show;

END Lib.
