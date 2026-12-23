MODULE ValueLib;
  (* Constants and types another module declares, for structuredvalues.mod. *)
  CONST imported* = "import";
  TYPE
    Name* = ARRAY 8 OF CHAR;
    Shape* = RECORD id*: INTEGER END;
    Circle* = RECORD (Shape) radius*: INTEGER END;
END ValueLib.
