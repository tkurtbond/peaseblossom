#!/bin/sh
. ../../testenv.sh
# Each case, chosen by the program's argument, under both size models; the
# output and exit status of each run are the expected text. The trap's
# offset in the program varies, so it is replaced by "0x...".
POC_IMPORT_PATH=../../../rtl/llvm
export POC_IMPORT_PATH
exe=$(basename "$PWD")
: >result
for model in -O2 -OC
do
  poc $model -o "$exe" -build heapexhausted.mod 2>&1 | grep -v '^semantic OK' >>result
  for case in 0 1 2 3 4 5 6 7 8 9
  do
    printf '== %s case %s\n' "$model" "$case" >>result
    "./$exe" "$case" >output 2>&1
    printf 'exit=%d\n' "$?" >>output
    sed "s/(at $exe+0x[0-9a-f]*)/(at $exe+0x...)/" output >>result
  done
done
rm -f output
. ../../testresult.sh
