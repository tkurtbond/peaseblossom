MODULE Lib;
  TYPE
    Node* = POINTER TO NodeDesc;
    NodeDesc* = RECORD value*: INTEGER END;
  VAR count*: INTEGER;

  PROCEDURE Add*(n: Node);
  BEGIN INC(count)
  END Add;

END Lib.
