#!/bin/sh
. ../../testenv.sh
# PLAN.md, bug 39: after the file of a one-file command (a file alone,
# -build, -check, -emit-llvm-ir, -show-interface, -dump-tokens and the
# rest), an argument of no kind that command takes is an error naming it
# and the kinds the command takes: a missing file, a second module's
# source (which adds that poc finds a module's imports itself and that
# -compile takes several), a .sym, a module's .o for a command but -build
# (which has its own message), a text file. A C or C++ file gets its own
# message from any command, -compile and -library too, after the file or
# as it. Each is refused with exit status 1; then the program alone
# builds and runs. The LLVM back end; vax-file-arguments has the VAX's.
unset POC_IMPORT_PATH POC_LIBRARY_PATH
rm -rf work && mkdir work && cd work || exit 1
: >../result
echo 'int helper(void) { return 1; }' >helper.c
cp helper.c helper.cpp
echo 'notes' >notes.txt
poc -compile ../Other.mod >>../result 2>&1
run() {
  echo "\$ poc $*" >>../result
  poc "$@" >>../result 2>&1
  echo "exit=$?" >>../result
}
run -build ../Prog.mod helper.c
run -build ../Prog.mod nosuch.c
run -build ../Prog.mod ../Other.mod
run ../Prog.mod Other.sym
run ../Prog.mod nosuch.txt
run ../Prog.mod Other.o
run -build ../Prog.mod notes.txt
run -check ../Prog.mod nosuch.c
run -check ../Prog.mod notes.txt
run -emit-llvm-ir ../Prog.mod ../Other.mod
run -show-interface ../Prog.mod Other.o
run -dump-tokens ../Prog.mod Other.sym
run helper.cpp
run -check helper.c
run -compile ../Prog.mod helper.cpp
run -library progs ../Prog.mod helper.c
run -build ../Prog.mod
./Prog >>../result
cd ..
rm -rf work
. ../../testresult.sh
