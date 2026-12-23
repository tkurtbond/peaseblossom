#!/bin/sh
. ../../testenv.sh
# PLAN.md, implementation enhancement 30: large arrays and records are
# copied by memmove, not as one LLVM value, whose compilation took clang up
# to hours. The program's output under both size models, then the .ll, for
# two word sizes, searched for a load, a store or an argument of an
# aggregate of more than 16 bytes (every array type here with a length of 3
# digits or more, and every record but the small Pair).
unset POC_IMPORT_PATH
exe=$(basename "$PWD")
poc -o "$exe" -build largecopies.mod >result 2>&1
"./$exe" >>result
rm -f *.sym
poc -OC -o "$exe" -build largecopies.mod >result.oc 2>&1
"./$exe" >>result.oc
cmp -s result result.oc || { echo "-OC output differs:" >>result; cat result.oc >>result; }
rm -f result.oc
large='(\[[0-9]{3,} x [^]]*\]|%"?[A-Za-z.]*(Base|Extended|Node)[A-Za-z.]*"?)'
for target in x86_64-unknown-linux-gnu i386-unknown-openbsd7.9; do
  rm -f *.sym
  POC_IMPORT_PATH=../../../rtl/llvm:../../../rtl/common poc -target $target -emit-llvm-ir largecopies.mod >ir.out 2>&1 || cat ir.out >>result
  for ll in CopyLib.ll largecopies.ll; do
    echo "-- $target $ll: large values" >>result
    grep -E "( = load( volatile)? | store( volatile)? |(call|define|declare) .*[(,] ?)$large[ ,)]" $ll >>result
    grep -c 'call void @llvm.memmove' $ll | sed 's/^0$/no memmove/; s/^[1-9][0-9]*$/memmove used/' >>result
  done
done
rm -f ir.out
. ../../testresult.sh
