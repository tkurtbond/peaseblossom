MODULE largeassign;
  (* the guard fails: trap 5, at the guard *)
  TYPE Base = RECORD n: INTEGER; text: ARRAY 40 OF CHAR END; Extended = RECORD (Base) m: INTEGER END;
  VAR b: Base; e: Extended;
  PROCEDURE Take(x: Extended); END Take;
  PROCEDURE P(VAR r: Base);
  BEGIN
    e := r(Extended)
  END P;
BEGIN
  P(e); P(b)
END largeassign.
