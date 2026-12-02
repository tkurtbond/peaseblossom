#!/bin/sh
. ../../testenv.sh
# PLAN.md, bug 39, for the VAX: after the file of a one-file command, an
# argument of no kind that command takes is an error naming it and the
# kinds the command takes: for -build only .cld, .obj and .opt files, so
# a .o is refused, naming .obj; a second module's source adds that poc
# finds a module's imports itself and that -compile takes several. A C or
# C++ file, given to any command, -compile and -library too, gets its own
# message: poc compiles no C for vax-dec-vms. Each is refused with exit
# status 1, before anything is written. The guest is not used;
# poc-file-arguments has the LLVM back end's.
unset POC_IMPORT_PATH POC_LIBRARY_PATH
rm -rf work && mkdir work && cd work || exit 1
: >../result
echo 'int helper(void) { return 1; }' >helper.c
cp helper.c helper.cpp
: >helper.o
echo 'notes' >notes.txt
run() {
  echo "\$ poc $*" >>../result
  poc "$@" >>../result 2>&1
  echo "exit=$?" >>../result
}
run -target vax-dec-vms -build ../Prog.mod helper.o
run -target vax-dec-vms ../Prog.mod helper.c
run -target vax-dec-vms -build ../Prog.mod ../Other.mod
run -target vax-dec-vms -build ../Prog.mod nosuch.sym
run -target vax-dec-vms -check ../Prog.mod notes.txt
run -emit-macro32 ../Prog.mod helper.o
run -emit-vax-object ../Prog.mod ../Other.mod
run -target vax-dec-vms -check helper.c
run -target vax-dec-vms -compile ../Prog.mod helper.cpp
run -target vax-dec-vms -library progs ../Prog.mod helper.c
ls | LC_ALL=C sort >>../result
cd ..
rm -rf work
. ../../testresult.sh
