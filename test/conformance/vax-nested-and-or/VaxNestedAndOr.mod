MODULE VaxNestedAndOr;
  (* PLAN.md bug 41: an & or OR used as a value, not as a condition,
     with another nested in its right side. ShortCircuit kept each left
     side's 0 or 1 in a pinned register while its right side was
     evaluated, one for each enclosing & or OR, and an element
     buffer[i + 6] pins two more, so R0-R5 ran out and poc refused
     EndsName ("an expression that needs more registers than R0-R5");
     found when vax-poc refused bug 39's first HoldsModule. Now a value
     whose right side is not a leaf jumps as a condition does and takes
     its register at the end; one whose right side is a leaf is as
     before. NestedOut prints what each gives, on both backends. *)
  TYPE Buffer* = POINTER TO ARRAY OF CHAR;

  VAR calls*: INTEGER;

  PROCEDURE Positive(k: INTEGER): BOOLEAN;
  BEGIN INC(calls); RETURN k > 0
  END Positive;

  PROCEDURE Same(p, q: BOOLEAN): BOOLEAN;
  BEGIN RETURN p = q
  END Same;

  (* whether buffer[i..i+5] (i = j) ends a name at i + 6: the end of the
     text, or a character that cannot be in a name *)
  PROCEDURE EndsName*(buffer: Buffer; i, j, length: INTEGER): BOOLEAN;
  BEGIN
    RETURN (i = j) & ((i + 6 = length) OR ~((CAP(buffer[i + 6]) >= "A") &
      (CAP(buffer[i + 6]) <= "Z") OR (buffer[i + 6] >= "0") & (buffer[i +
      6] <= "9") OR (buffer[i + 6] = "_") OR (buffer[i + 6] = "$")))
  END EndsName;

  (* nested in an assignment and an argument, and with a call on a path
     the left side can skip *)
  PROCEDURE Mixed*(a, b, c: BOOLEAN; k: INTEGER; VAR x, y: BOOLEAN);
  BEGIN
    x := a & (b OR c & Positive(k));
    y := ~Same(a OR (b & ~c), (k # 0) & (Positive(k) OR c))
  END Mixed;
END VaxNestedAndOr.
