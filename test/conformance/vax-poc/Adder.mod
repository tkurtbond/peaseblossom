MODULE Adder;
(* the module of the library POC.EXE builds on VAX/VMS (PLAN.md, "Ongoing
   implementation enhancements", item 34): AdderUse imports it *)

  PROCEDURE Sum*(a, b: INTEGER): INTEGER;
  BEGIN
    RETURN a + b
  END Sum;

END Adder.
