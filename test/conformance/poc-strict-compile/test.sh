#!/bin/sh
. ../../testenv.sh
# -strict holds the modules named on the command line to Oberon2.pdf under
# -compile and -library too, on both back ends, not only a program
# (PLAN.md, "Ongoing bug fixing", 44: until 2026-12-06 only what the parser
# finds was reported there, as a VAR section after a procedure, not what
# the checker finds, as HUGEINT); their imports are exempt, and an error
# the parser finds is reported once.
rtl=../../../rtl/vax
: >result
for target in llvm vax; do
  if [ $target = vax ]; then set -- -target vax-dec-vms -import-path ../$rtl; else set --; fi
  for f in StrictUse StrictOwn StrictLate; do
    rm -rf out; mkdir out
    (cd out && poc "$@" -import-path .. -strict -compile ../$f.mod >../out.txt 2>&1
     echo "$target -compile $f exit $?" >>../result)
    sed 's|^\.\./||' out.txt >>result
  done
  rm -rf out; mkdir out
  (cd out && poc "$@" -strict -output-dir lib -library L ../StrictOwn.mod >../out.txt 2>&1
   echo "$target -library StrictOwn exit $?" >>../result)
  sed 's|^\.\./||' out.txt >>result
done
rm -rf out out.txt
. ../../testresult.sh
