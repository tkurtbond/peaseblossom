#!/bin/sh
. ../../testenv.sh
# PLAN.md bug 41: an & or OR value with another nested in its right
# side, which ran R0-R5 out. poc -emit-macro32's output for
# VaxNestedAndOr.mod against the reviewed expected-vax.mar, assembled on
# the VAX where the development system can be used (../../vaxfixture.sh).
# Then NestedOut, built by the LLVM backend and run here, which must
# print output.expected; the same program built for the VAX and run there
# is in test/vax-suite.list.
. ../../vaxfixture.sh
: >result
vax_mar VaxNestedAndOr
rm -f *.sym
poc -o vax-nested-and-or -build NestedOut.mod >>result 2>&1
echo "LLVM build exit $?" >>result
./vax-nested-and-or >output 2>&1
echo "exit $?" >>output
cmp -s output output.expected || { echo "the LLVM backend's output:" >>result; diff output.expected output >>result; }
rm -f output
. ../../testresult.sh
