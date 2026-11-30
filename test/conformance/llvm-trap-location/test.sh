#!/bin/sh
. ../../testenv.sh
# Each case, chosen by the program's argument, under both size models, built
# with -trap-location; then case 0 once without the switch, where the
# message has no location. Case 10's heap trap is the runtime's, with no
# location but the NEW's offset in the program, which varies: "0x...".

POC_IMPORT_PATH=../../../rtl/llvm
export POC_IMPORT_PATH
exe=$(basename "$PWD")
: >result
for model in -O2 -OC
do
  poc $model -import-path lib -trap-location -o "$exe" -build traplocation.mod 2>&1 \
    | grep -v '^semantic OK' >>result
  for case in 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15
  do
    printf '== %s case %s\n' "$model" "$case" >>result
    "./$exe" "$case" >output 2>&1
    printf 'exit=%d\n' "$?" >>output
    sed "s/(at $exe+0x[0-9a-f]*)/(at $exe+0x...)/" output >>result
  done
done
poc -import-path lib -o "$exe" -build traplocation.mod 2>&1 | grep -v '^semantic OK' >>result
printf '== without -trap-location, case 0\n' >>result
"./$exe" 0 >>result 2>&1
printf 'exit=%d\n' "$?" >>result
rm -f output
. ../../testresult.sh
