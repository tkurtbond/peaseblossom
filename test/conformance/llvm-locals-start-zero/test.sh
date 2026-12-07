#!/bin/sh
. ../../testenv.sh
# Locals read before they are surely assigned start at zero (PLAN.md,
# "Ongoing implementation enhancements", 21, candidate H), under both size
# models; built for the VAX and run there by tools/vax-suite as well.
POC_IMPORT_PATH=../../../rtl/llvm
export POC_IMPORT_PATH
exe=$(basename "$PWD")
: >result
for model in -O2 -OC
do
  echo "== $model" >>result
  poc $model -o "$exe" -build localszero.mod >build.out 2>&1
  grep -v '^semantic OK' build.out >>result
  "./$exe" >>result
done
rm -f build.out
. ../../testresult.sh
