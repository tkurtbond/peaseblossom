#!/bin/sh
. ../../testenv.sh
# The stack growing, a size it fits in, sizes that overflow; both models.
POC_IMPORT_PATH=../../../rtl/llvm
export POC_IMPORT_PATH
exe=$(basename "$PWD")
: >result
run () {
  printf '== %s %s\n' "$model" "$*" >>result
  env "$@" >>result 2>&1
  printf 'exit=%d\n' "$?" >>result
}
for model in -O2 -OC
do
  poc $model -o "$exe" -build gcmarkstack.mod 2>&1 | grep -v '^semantic OK' >>result
  run "./$exe"
  run POC_HEAP_MARK_STACK=1000000 "./$exe"
  run POC_HEAP_MARK_STACK=16384 "./$exe"
  run POC_HEAP_MARK_STACK=100 "./$exe"
done
. ../../testresult.sh
