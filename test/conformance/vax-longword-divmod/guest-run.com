$ ! PLAN.md, "Ongoing implementation enhancements", 21, candidate C:
$ ! LONGWORDDIVMOD.COM, which poc -build wrote, run after poc's runtime
$ ! is assembled; then the image, which prints what the LLVM backend's
$ ! prints. Everything made is deleted
$ SET NOON
$ MACRO/OBJECT POCRTL.MAR
$ S = $STATUS
$ IF S THEN @LONGWORDDIVMOD
$ IF S THEN S = $STATUS
$ WRITE SYS$OUTPUT "build status: ", S
$ IF S THEN RUN LONGWORDDIVMOD.EXE
$ IF S THEN WRITE SYS$OUTPUT "run status: ", $STATUS
$ DELETE/NOLOG POCRTL.OBJ;*,OUT.OBJ;*,LINEOUTPUT.OBJ;*,FORMATTEDOUTPUT.OBJ;*,FORMATTEDTEXT.OBJ;*,REALDIGITS.OBJ;*
$ DELETE/NOLOG LONGWORDDIVMOD.OBJ;*,LONGWORDDIVMOD.OPT;*,LONGWORDDIVMOD.EXE;*
$ EXIT 1
