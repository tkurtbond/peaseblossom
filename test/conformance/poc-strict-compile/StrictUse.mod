MODULE StrictUse;
  (* Oberon2.pdf only, importing a module that is not *)
  IMPORT StrictWide;
  VAR n: LONGINT;
BEGIN
  n := SHORT(StrictWide.count)
END StrictUse.
