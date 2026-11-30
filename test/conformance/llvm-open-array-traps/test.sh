#!/bin/sh
. ../../testenv.sh
# Like llvm-pointer-traps: each program's stdout and stderr (the trap's own
# message) and exit status go into "result". Every program prints "A", then
# must trap before it can print "B". toobig's NEW asks for more than the
# heap can supply, which traps 11 (PLAN.md, "Ongoing implementation
# enhancements", 15), as for a record; its message names the NEW's place
# as an offset in the program, which differs by host, so it is masked.
POC_IMPORT_PATH=../../../rtl/llvm
export POC_IMPORT_PATH
: >result
for name in paramindex paramnegative pointerindex matrixindex nilelement nillength zerolength negativelength zeroinner overflow toobig
do
  echo "== $name" >>result
  poc -o "$name.exe" -build "$name.mod" >/dev/null
  "./$name.exe" >output 2>&1
  status=$?
  sed 's/(at [^)]*)/(at ...)/' output >>result
  printf '\nexit=%d\n' "$status" >>result
done
rm -f output
. ../../testresult.sh
