#!/bin/sh
. ../../testenv.sh
# Library item 9 step 4 (doc/research/file-name-operations-survey.md,
# 5.7): Directories' listing (OpenListing, NextEntry, CloseListing) of a
# tree made here, with a symbolic link, built for -O2 and -OC; the -OC
# run must print what the -O2 run printed. vax-directory-listing runs the
# same program on VMS.
POC_IMPORT_PATH=../../../rtl/common:../../../rtl/llvm
export POC_IMPORT_PATH
exe=$(basename "$PWD")
rm -rf tree
mkdir tree tree/sub tree/empty
echo alpha >tree/alpha.mod
echo beta >tree/Beta.txt
echo inner >tree/sub/inner.txt
ln -s alpha.mod tree/link
: >result
for model in -O2 -OC
do
  poc $model -o "$exe" -build DirectoriesUse.mod 2>&1 | grep -v '^semantic OK' >>result
  "./$exe" >"output$model" 2>&1
  echo "$model: exit $?" >>result
done
cat output-O2 >>result
cmp -s output-O2 output-OC || diff output-O2 output-OC >>result
rm -f "$exe" output-O2 output-OC
rm -rf tree
. ../../testresult.sh
