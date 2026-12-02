#!/bin/sh
. ../../testenv.sh
# Builds every runtime fixture that has a program to run as a real 32-bit
# executable (-target i686-unknown-linux-gnu on Linux, the -m32 triple of
# the host on a BSD - see i686_triple; it also proves -build now
# links for the target rather than the host) and checks that its output is
# exactly what its 64-bit sibling fixture expects: the word size must not
# change what a program prints. Skips itself, still passing, on a machine
# that cannot run 32-bit x86 executables (see i686_can_run).
if ! i686_can_run
then
  echo "SKIPPED: no 32-bit x86 C runtime here (Fedora: dnf install glibc-devel.i686)"
  printf 'PASSED (skipped): %s\n\n' "$PWD"
  exit 0
fi

here=$PWD
triple=$(i686_triple)
: >result

# name of a sibling fixture, its main source file, the arguments it is
# started with
check() {
  dir=$1; src=$2
  shift 2
  # the sibling's own directory, so its library modules are found; every
  # generated file goes to this fixture's directory instead
  ( cd "../$dir" &&
    POC_IMPORT_PATH=../../../rtl/llvm \
      poc -target $triple -output-dir "$here" -o "$here/program.i686" -build "$src" >/dev/null 2>&1 )
  if [ -x program.i686 ]
  then
    file program.i686 | grep -q 'ELF 32-bit' || echo "$dir: NOT A 32-BIT EXECUTABLE" >>result
    # standard input is the fixture's input.txt if it has one
    input=/dev/null
    [ -f "../$dir/input.txt" ] && input="../$dir/input.txt"
    ./program.i686 "$@" <"$input" >program.out 2>&1
    cp "../$dir/expected" want.out
    if diff -b want.out program.out >/dev/null
    then echo "$dir: same" >>result
    else echo "$dir: DIFFERENT" >>result; diff -b want.out program.out >>result
    fi
  else
    echo "$dir: BUILD FAILED" >>result
  fi
  rm -f program.i686 program.out want.out *.ll *.sym
}

check llvm-hello-world hello.mod
check llvm-const-decls const-decls.mod
check llvm-arrays-records arrrecflow.mod
check llvm-control-flow ctrlflow.mod
check llvm-procedures procs.mod
check llvm-nested-basic nestedbasic.mod
check llvm-nested-features nestedfeatures.mod
check llvm-nested-uplevel nesteduplevel.mod
check llvm-nested-params nestedparams.mod
check llvm-nested-deep nesteddeep.mod
check llvm-nested-gc nestedgc.mod
check llvm-nested-import client.mod
check llvm-predeclared predeclared.mod
check llvm-multi-module client.mod
check llvm-reals realarithmetic.mod
check llvm-sets sets.mod
check llvm-char-arrays chararrays.mod
check llvm-string-consts client.mod
check llvm-system system.mod
check llvm-gc-collect gc.mod
check llvm-gc-tracing gctracing.mod
check llvm-pointers pointers.mod
check llvm-type-guards guards.mod
check llvm-pointer-shapes shapes.mod
check llvm-short-circuit shortcircuit.mod
check llvm-gc-new gcnew.mod
check llvm-pointers-multi-module client.mod
check llvm-type-bound bound.mod
check llvm-var-record-params varrec.mod
check llvm-type-bound-multi-module client.mod
check llvm-trees-dispatch treesdispatch.mod
check llvm-open-array-params openparams.mod
check llvm-open-array-new opennew.mod
check llvm-open-array-many-dimensions manydims.mod
check llvm-trees-strings treesclient.mod
check llvm-procedure-values procvals.mod
check llvm-procedure-values-import client.mod
check llvm-ash-max-min ashmaxmin.mod
check llvm-hugeint-arithmetic hugeint.mod
check llvm-const-fold constfold.mod
check llvm-const-fold-import client.mod
check llvm-console consoletest.mod
check llvm-console-extra consoleextra.mod
check llvm-platform-extra platformextra.mod
check llvm-files filestest.mod
check llvm-files-extra filesextra.mod
check llvm-modules modulestest.mod alpha "two words" "" 42 -7
check llvm-out outtest.mod
check llvm-out-extra outextra.mod
check llvm-err errtest.mod
check llvm-in intest.mod
check llvm-in-extra inextra.mod
check llvm-strings stringstest.mod
check llvm-strings-extra stringsextra.mod
check llvm-math mathtest.mod
check llvm-mathl mathltest.mod
check llvm-math-extra mathextra.mod
check llvm-system-shifts shiftstest.mod
check llvm-system-bytes bytestest.mod
check llvm-system-extra systemextra.mod
check llvm-cardinal cardinal.mod
check llvm-for-loop-end forend.mod
. ../../testresult.sh
