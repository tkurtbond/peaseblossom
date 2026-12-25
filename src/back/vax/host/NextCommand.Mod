MODULE NextCommand;

  (* rtl/vax/NextCommand.Mod's interface, for poc built for Linux and the
     BSDs, and Stage 0 under voc: only poc on VMS runs the procedure it
     writes (doc/developer/vax-macro32-backend.md, section 24), so Run is
     never called here. *)

  CONST
    maxLength* = 255;
    noInterpreter* = 1409916;

  PROCEDURE Run*(command: ARRAY OF CHAR): LONGINT;
  BEGIN
    RETURN noInterpreter
  END Run;

END NextCommand.
