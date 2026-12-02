$ ! vax-kept-line (PLAN.md, bug 35): poc's runtime and Coroutines' switch,
$ ! COROUTINESWITCH.MAR, are assembled; then KEPTLINE.COM, which poc
$ ! -build wrote, links the program, and it runs as a foreign command,
$ ! once for each of its cases (KeptLine.mod), with SYS$OUTPUT and
$ ! SYS$ERROR two files defined /USER_MODE, as tools/vax-suite runs a
$ ! program; after each run its status and both files are shown, and
$ ! deleted, every version of each (vax_mask=yes masks the PCs). Last, case 0 runs with
$ ! SYS$OUTPUT a file in a directory that does not exist, so the exit
$ ! handler cannot write the line there and writes it to SYS$ERROR.
$ ! Everything made is deleted
$ SET NOON
$ MACRO/OBJECT POCRTL.MAR
$ S = $STATUS
$ IF S THEN MACRO/OBJECT COROUTINESWITCH.MAR
$ IF S THEN S = $STATUS
$ IF S THEN @KEPTLINE
$ IF S THEN S = $STATUS
$ WRITE SYS$OUTPUT "build status: ", S
$ IF .NOT. S THEN GOTO CLEAN
$ KEPTLINE := $'F$ENVIRONMENT("DEFAULT")'KEPTLINE
$ CASE = 0
$NEXT_CASE:
$ IF CASE .GT. 4 THEN GOTO FALLBACK
$ WRITE SYS$OUTPUT "== case ", CASE
$ DEFINE/USER_MODE SYS$OUTPUT KEPTLINE.OUT
$ DEFINE/USER_MODE SYS$ERROR KEPTLINE.ERR
$ KEPTLINE 'CASE'
$ WRITE SYS$OUTPUT "status: ", $STATUS
$ GOSUB SHOW
$ CASE = CASE + 1
$ GOTO NEXT_CASE
$FALLBACK:
$ WRITE SYS$OUTPUT "== case 0, SYS$OUTPUT in no directory"
$ DEFINE/USER_MODE SYS$OUTPUT SYS$LOGIN_DEVICE:[NOSUCHDIRECTORY]KEPTLINE.OUT
$ DEFINE/USER_MODE SYS$ERROR KEPTLINE.ERR
$ KEPTLINE 0
$ WRITE SYS$OUTPUT "status: ", $STATUS
$ GOSUB SHOW
$ DELETE/SYMBOL KEPTLINE
$CLEAN:
$ DELETE/NOLOG POCRTL.OBJ;*,COROUTINESWITCH.OBJ;*
$ DELETE/NOLOG KEPTLINE.OBJ;*,ARGS.OBJ;*,MODULES.OBJ;*,PLATFORM.OBJ;*,GARBAGECOLLECTEDHEAP.OBJ;*,COROUTINES.OBJ;*
$ DELETE/NOLOG OUT.OBJ;*,LINEOUTPUT.OBJ;*,FORMATTEDOUTPUT.OBJ;*,FORMATTEDTEXT.OBJ;*,REALDIGITS.OBJ;*
$ IF F$SEARCH("KEPTLINE.OPT") .NES. "" THEN DELETE/NOLOG KEPTLINE.OPT;*
$ IF F$SEARCH("KEPTLINE.EXE") .NES. "" THEN DELETE/NOLOG KEPTLINE.EXE;*
$ EXIT 1
$SHOW:
$ WRITE SYS$OUTPUT "-- SYS$OUTPUT"
$ NAME = "KEPTLINE.OUT"
$ GOSUB SHOW_FILE
$ WRITE SYS$OUTPUT "-- SYS$ERROR"
$ NAME = "KEPTLINE.ERR"
$ GOSUB SHOW_FILE
$ RETURN
$ ! every version of NAME, the newest first, each after its version
$ ! number: a second opening of SYS$OUTPUT or SYS$ERROR makes a new one
$SHOW_FILE:
$ FILE = F$SEARCH(NAME + ";*", 1)
$ IF FILE .EQS. "" THEN GOTO SHOW_DONE
$ WRITE SYS$OUTPUT "- ", F$PARSE(FILE,,,"VERSION")
$ TYPE 'FILE'
$ GOTO SHOW_FILE
$SHOW_DONE:
$ IF F$SEARCH(NAME) .NES. "" THEN DELETE/NOLOG 'NAME';*
$ RETURN
