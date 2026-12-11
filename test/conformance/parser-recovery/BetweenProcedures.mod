MODULE BetweenProcedures;
  VAR a: INTEGER;

  PROCEDURE P;
  BEGIN a := 1
  END P;

  this is not a declaration;

  PROCEDURE Q;
  BEGIN P
  END Q;

BEGIN
  Q
END BetweenProcedures.
