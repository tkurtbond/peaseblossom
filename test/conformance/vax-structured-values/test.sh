#!/bin/sh
. ../../testenv.sh
# PLAN.md, bug 53: the VAX back end takes ../llvm-structured-values'
# programs, a guarded VAR record parameter used as a value among them. Only
# compiled here; test/vax-suite.list builds and runs them on the guest. A
# fixture of its own, since make check-opt2 leaves out those for the VAX.
source=../llvm-structured-values
: >result
for program in structuredvalues smallassign smallvalue largeassign largevalue; do
  poc -target vax-dec-vms -import-path $source -import-path ../../../rtl/vax -import-path ../../../rtl/common \
    -emit-macro32 $source/$program.mod >output 2>&1
  status=$?
  [ $status -eq 0 ] || cat output >>result
  echo "$program: exit $status" >>result
done
rm -f output
. ../../testresult.sh
