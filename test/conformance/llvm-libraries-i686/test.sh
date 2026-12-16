#!/bin/sh
. ../../testenv.sh
# Phase 12 step 2h: libraries at the other word size. llvm-libraries' shapes
# (Lists, and Stacks, which imports it) built for 32-bit x86 (i686_triple),
# on a poc-rtl built for it too, under -O2 and -OC: each library's files, a
# program linked with them statically, 32-bit and printing what
# llvm-libraries' main prints, and linked with the shared libraries, which
# must print the same (only where i686_can_run_shared: not NetBSD amd64). Then what fails with
# a message: shapes on the path without the poc-rtl it needs, and a Lists.sym
# that does not match the shapes manifest (copied in from a Lists with one
# more procedure). Skips itself, still passing, where 32-bit x86 programs
# cannot run (i686_can_run). The triple, keys and OpenBSD's .so.0.0 are
# masked.
if ! i686_can_run
then
  echo "SKIPPED: no 32-bit x86 C runtime here (Fedora: dnf install glibc-devel.i686)"
  printf 'PASSED (skipped): %s\n\n' "$PWD"
  exit 0
fi
unset POC_IMPORT_PATH POC_LIBRARY_PATH
triple=$(i686_triple)
shared=
if i686_can_run_shared
then shared=yes
else echo "SKIPPED the shared libraries: no 32-bit shared C library here"
fi
mask() {
  sed -e "s|$triple|<i686>|g" -e 's/[0-9a-f]\{16\}/<key>/g' -e 's/\.so\.0\.0/.so/g'
}
# the output of building a library, less the linker's warnings: on NetBSD
# amd64 its shared library for 32-bit x86 takes the static libc.a's code,
# and ld warns about the text relocations that makes
library() {
  grep -v '^[^ ]*ld: .*warning' | mask
}
poc() { command poc -clear-library-path -target $triple "$@"; }
# whether the executable $1 is 32-bit, and what it prints
run() {
  file "$1" | grep -q 'ELF 32-bit' && echo "$1: 32-bit" || echo "$1: NOT 32-BIT"
  "./$1"
}
rm -rf work && mkdir work && cd work || exit 1
: >../result
for model in O2 OC; do
  echo "== -$model" >>../result
  poc -$model -output-dir lib -library poc-rtl ../../../../rtl/llvm/*.Mod ../../../../rtl/common/*.Mod 2>&1 | library >>../result
  poc -$model -library-path lib -output-dir lib -library shapes \
    ../../llvm-libraries/src/Lists.Mod ../../llvm-libraries/src/Stacks.Mod 2>&1 | library >>../result
  ls lib/$triple/$model | grep -e '^lib' -e '\.library$' | mask | LC_ALL=C sort >>../result
  poc -$model -library-path lib -o main$model -build ../../llvm-libraries/main.mod 2>&1 | mask >>../result
  run main$model >main$model.out
  cat main$model.out >>../result
  # the shared libraries where a 32-bit program can use them; what it
  # prints must be what the static one did, and only a difference is kept
  if [ -n "$shared" ]
  then
    poc -$model -library-path lib -shared-libraries -o mains$model -build ../../llvm-libraries/main.mod \
      >mains$model.build 2>&1 || mask <mains$model.build >>../result
    run mains$model 2>&1 | sed "s/^mains$model/main$model/" >mains$model.out
    cmp -s main$model.out mains$model.out || { echo "mains$model DIFFERS:"; cat mains$model.out; } >>../result
  fi
done
echo "== shapes without the poc-rtl it needs" >>../result
mkdir -p alone/$triple/O2 && cp lib/$triple/O2/Lists.* lib/$triple/O2/Stacks.* lib/$triple/O2/*shapes* alone/$triple/O2/
poc -library-path alone -o main -build ../../llvm-libraries/main.mod 2>&1 | mask >>../result
echo "== a Lists.sym the manifest does not have" >>../result
mkdir other && awk '/^BEGIN/ { print "  PROCEDURE Extra*;"; print "  END Extra;" } { print }' \
  ../../llvm-libraries/src/Lists.Mod >other/Lists.Mod
(cd other && poc -library-path ../lib -compile Lists.Mod >/dev/null 2>&1)
cp other/Lists.sym lib/$triple/O2/Lists.sym
poc -library-path lib -o main -build ../../llvm-libraries/main.mod 2>&1 | sed "s|$PWD/||" | mask >>../result
cd ..
rm -rf work
. ../../testresult.sh
