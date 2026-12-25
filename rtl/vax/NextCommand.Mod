MODULE NextCommand;

  (* A DCL command for VMS to run when this program ends, by
     LIB$DO_COMMAND: poc on VMS runs the procedure it has just written
     with it (doc/developer/vax-macro32-backend.md, section 24). VAX only:
     rtl/llvm has no such module, and poc built elsewhere has
     src/back/vax/host's, which is never called. It is here, not in
     src/back/vax/vms, because an external procedure is an extension, and
     poc's own source is strict Oberon2.pdf (make check-strict).

     Run does not return when it works: the image ends by $EXIT, so its
     exit handlers run (finalizers, and Out's last line without an Ln), and
     then the command interpreter runs the command in the same process, in
     place of the image: a command procedure that ran the program sees the
     command's status as the program's, and goes on with its next line. *)

  IMPORT SYSTEM;

  CONST
    (* the longest command LIB$DO_COMMAND is given here *)
    maxLength* = 255;
    (* LIB$_NOCLI: the process has no command interpreter, as a detached
       process that runs an image has none *)
    noInterpreter* = 1409916;

  PROCEDURE ["VMS", "LIB$DO_COMMAND"] DoCommand(command-: ARRAY OF CHAR): SYSTEM.INT32;

  (* Ends the program and has VMS run command, at most maxLength
     characters. Returns only when it cannot: LIB$DO_COMMAND's status. *)
  PROCEDURE Run*(command: ARRAY OF CHAR): LONGINT;
  BEGIN
    RETURN DoCommand(command)
  END Run;

END NextCommand.
