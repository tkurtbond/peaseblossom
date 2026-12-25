#!/bin/sh
. ../../testenv.sh
# PLAN.md, "Ongoing implementation enhancements", item 35: poc refuses
# the options only the VAX back end has, -vax-objects and -vax-macro32,
# for an LLVM target, the host's or one named, where they would do
# nothing: before the command and after the file, with every kind of
# command. They are taken with -target vax-dec-vms, wherever it is given,
# and with -emit-macro32, which implies it.
: >result
rm -f Empty.mar Empty.sym
run() {
  echo "== poc $*" >>result
  poc "$@" >>result 2>&1
  echo "exit $?" >>result
}
run -vax-objects Empty.mod
run -vax-macro32 -build Empty.mod
run -build Empty.mod -vax-objects
run -vax-macro32 -vax-objects -compile Empty.mod
run -vax-objects -library Lib Empty.mod
run -vax-objects -install-library Lib
run -vax-objects -check Empty.mod
run -vax-macro32 -emit-llvm-ir Empty.mod
run -target x86_64-redhat-linux-gnu -vax-objects -build Empty.mod
run -target vax-dec-vms -vax-objects -check Empty.mod
run -vax-macro32 -check Empty.mod -target vax-dec-vms
# item 34: -no-exec is the VAX back end's too, for the commands that
# write a procedure; on Unix it is taken and changes nothing
run -no-exec Empty.mod
run -no-exec -library Lib Empty.mod
run -no-exec -check Empty.mod
run -target vax-dec-vms -no-exec -check Empty.mod
run -no-exec -emit-macro32 Empty.mod
written() {
  echo "written: $(ls | grep -v -e '^Empty\.mod$' -e '^expected$' -e '^result$' -e '^test\.sh$' | LC_ALL=C sort | tr '\n' ' ')" >>result
}
written
run -vax-objects -emit-macro32 Empty.mod
written
rm -f Empty.mar Empty.sym
run -target vax-dec-vms -no-exec -compile Empty.mod
written
rm -f Empty.com Empty.mar Empty.sym
run -target vax-dec-vms -vax-objects -no-exec -compile Empty.mod
written
rm -f Empty.com Empty.obj Empty.sym
. ../../testresult.sh
