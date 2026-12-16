#!/bin/sh
. ../../testenv.sh
# Each run sets the names it names, under both size models; the output and
# exit status of each run are the expected text. A trap's offset in the
# program varies, so it is replaced by "0x...".
POC_IMPORT_PATH=../../../rtl/llvm
export POC_IMPORT_PATH
exe=$(basename "$PWD")
: >result
run () {
  printf '== %s %s\n' "$model" "$*" >>result
  env "$@" >output 2>&1
  printf 'exit=%d\n' "$?" >>output
  sed "s/(at $exe+0x[0-9a-f]*)/(at $exe+0x...)/" output >>result
}
for model in -O2 -OC
do
  poc $model -o "$exe" -build gcenvironment.mod 2>&1 | grep -v '^semantic OK' >>result
  # the program's settings, then each name's winning over them
  run "./$exe" 0 400
  run POC_HEAP_GROWTH=150 "./$exe" 0 150
  run "./$exe" 1
  run POC_HEAP_LIMIT=1M "./$exe" 1
  run POC_HEAP_LIMIT=1048576 "./$exe" 1
  run POC_HEAP_LIMIT=64m "./$exe" 1
  run POC_HEAP_LIMIT=1g "./$exe" 1
  run "./$exe" 2
  run POC_HEAP_CHUNK=2K "./$exe" 2
  run POC_HEAP_MARK_STACK=1 "./$exe" 3
  run POC_HEAP_FUTILE=0,1 "./$exe" 3
  run POC_HEAP_FUTILE=2,5 POC_HEAP_CHUNK=1024 "./$exe" 3
  # values ignored, each with its line on standard error
  run POC_HEAP_LIMIT=0 POC_HEAP_CHUNK=1023 POC_HEAP_GROWTH=124 \
      POC_HEAP_FUTILE=100,5 POC_HEAP_MARK_STACK=0 "./$exe" 3
  run POC_HEAP_LIMIT=12X POC_HEAP_CHUNK=512M POC_HEAP_GROWTH=1001 \
      POC_HEAP_FUTILE=2,0 POC_HEAP_MARK_STACK=abc "./$exe" 3
  run POC_HEAP_LIMIT=99999999999999999999G POC_HEAP_CHUNK= \
      POC_HEAP_GROWTH=" 150" POC_HEAP_FUTILE=2 POC_HEAP_MARK_STACK=99999999999999999999 "./$exe" 3
  run POC_HEAP_LIMIT=8589934592G POC_HEAP_FUTILE=2,5x POC_HEAP_GROWTH=150% "./$exe" 3
  run POC_HEAP_GROWTH=150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150150 "./$exe" 3
done
rm -f output
. ../../testresult.sh
