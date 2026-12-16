#!/bin/sh
. ../../testenv.sh
# A table of names through every procedure of FileNames in each syntax;
# the -OC run must print what the -O2 run printed.
POC_IMPORT_PATH=../../../rtl/common:../../../rtl/llvm
export POC_IMPORT_PATH
exe=$(basename "$PWD")
: >result
for model in -O2 -OC
do
  poc $model -o "$exe" -build FileNamesUse.mod 2>&1 | grep -v '^semantic OK' >>result
  "./$exe" >"output$model" 2>&1
  echo "$model: exit $?" >>result
done
cat output-O2 >>result
cmp -s output-O2 output-OC || diff output-O2 output-OC >>result
rm -f "$exe" output-O2 output-OC
. ../../testresult.sh
