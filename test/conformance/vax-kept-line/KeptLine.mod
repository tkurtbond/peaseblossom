MODULE KeptLine;
  (* On VAX/VMS (PLAN.md, bug 35): the line Out is keeping, written but
     not ended, when the program ends by a severe condition before it has
     written anything to SYS$OUTPUT, a file. Before the fix VMS's
     traceback opened the file first, and the line was lost; now the
     program's start's handler, POC_LINES_HANDLER, writes it before the
     traceback, and when the exit handler cannot write it to SYS$OUTPUT at
     all it goes to SYS$ERROR. The case is the first argument:
       0  the program ends normally (the exit handler writes the line)
       1  an access violation in the module's body
       2  LIB$STOP of SS$_ABORT
       3  an access violation in a coroutine
       4  LIB$SIGNAL of a warning, SS$_ENDOFFILE: the program goes on, and
          its lines go to SYS$ERROR, the traceback has SYS$OUTPUT (bug 40) *)
  IMPORT SYSTEM, Args, Coroutines, Out;

  CONST
    abort = 2CH;  (* SS$_ABORT *)
    endOfFile = 870H;  (* SS$_ENDOFFILE, a warning *)

  VAR
    case: LONGINT;
    main, worker: Coroutines.Coroutine;

  PROCEDURE ["VMS", "LIB$STOP"] Stop(condition: LONGINT);
  PROCEDURE ["VMS", "LIB$SIGNAL"] Signal(condition: LONGINT);

  PROCEDURE Body;
  BEGIN
    Out.String("in coroutine ");
    SYSTEM.PUT(0, 1)
  END Body;

BEGIN
  Args.GetInt(1, case);
  Out.String("before ");
  IF case = 1 THEN
    SYSTEM.PUT(0, 1)
  ELSIF case = 2 THEN
    Stop(abort)
  ELSIF case = 3 THEN
    Coroutines.Init(Body, Coroutines.DefaultStackSize, worker);
    Coroutines.Transfer(main, worker)
  ELSIF case = 4 THEN
    Signal(endOfFile);
    Out.String("after"); Out.Ln;
    Out.String("next"); Out.Ln
  END
END KeptLine.
