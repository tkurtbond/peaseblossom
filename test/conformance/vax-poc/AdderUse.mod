MODULE AdderUse;
(* a program that uses the library Adder.mod is in, built by POC.EXE on
   VAX/VMS from one command (PLAN.md, "Ongoing implementation
   enhancements", item 34) *)
  IMPORT Adder;

  VAR status: LONGINT;

  PROCEDURE ["VMS", "LIB$PUT_OUTPUT"] PutOutput(text: ARRAY OF CHAR): LONGINT;

BEGIN
  IF Adder.Sum(2, 3) = 5 THEN status := PutOutput("Adder says 5")
  ELSE status := PutOutput("Adder is wrong")
  END
END AdderUse.
