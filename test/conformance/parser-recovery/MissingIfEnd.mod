MODULE MissingIfEnd;
  VAR a: INTEGER;

  PROCEDURE P(x: INTEGER);
  BEGIN
    IF x > 0 THEN a := x
  END P;

  PROCEDURE Q(y: INTEGER): INTEGER;
  BEGIN
    RETURN y + a
  END Q;

BEGIN
  P(1); a := Q(a)
END MissingIfEnd.
