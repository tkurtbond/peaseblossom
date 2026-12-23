#!/bin/sh
. ../../testenv.sh
# PLAN.md, bug 53: named string constants for small character arrays, and
# guarded VAR record parameters as values: assigned, and passed to value
# and read-only parameters. Under both size models, the same output; at
# -opt 2 too; then guards that fail, each trapping at the guard.
# vax-structured-values compiles the same programs for the VAX, and
# test/vax-suite.list runs them on the guest.
unset POC_IMPORT_PATH
exe=$(basename "$PWD")
: >result
for options in "-O2" "-OC" "-O2 -opt 2"; do
  rm -f *.sym
  poc $options -o "$exe" -build structuredvalues.mod >output 2>&1
  "./$exe" >>output 2>&1
  if [ -s result ]; then
    cmp -s result output || { echo "$options output differs:"; cat output; } >>differences
  else
    cp output result
  fi
done
[ -f differences ] && cat differences >>result
rm -f output differences
for program in smallassign smallvalue largeassign largevalue; do
  poc -trap-location -o "$exe" -build $program.mod >>result 2>&1
  "./$exe" >>result 2>&1
  echo "$program: exit $?" >>result
done
. ../../testresult.sh
