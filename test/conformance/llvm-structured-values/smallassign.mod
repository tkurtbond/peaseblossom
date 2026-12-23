MODULE smallassign;
  (* the guard fails: trap 5, at the guard *)
  TYPE Base = RECORD n: INTEGER END; Extended = RECORD (Base) m: INTEGER END;
  VAR b: Base; e: Extended;
  PROCEDURE Take(x: Extended); END Take;
  PROCEDURE P(VAR r: Base);
  BEGIN
    e := r(Extended)
  END P;
BEGIN
  P(e); P(b)
END smallassign.
