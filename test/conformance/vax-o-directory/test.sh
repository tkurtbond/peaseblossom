#!/bin/sh
. ../../testenv.sh
# PLAN.md, "Ongoing bug fixing", bug 55: poc -target vax-dec-vms -build
# -o in a directory that does not exist, or that is a file, is an error of
# poc's with exit status 1, before any module is compiled, where the
# runtime stopped the program with status 99. A directory that is there,
# and one -output-dir makes, are taken.
: >result
rm -rf work
mkdir work
cp Sums.mod work
run() {
  echo "== poc $*" >>result
  (cd work && poc "$@") >>result 2>&1
  echo "exit $?" >>result
  (cd work && find . -type f ! -name Sums.mod | LC_ALL=C sort) >>result
}
run -target vax-dec-vms -o bin/Sums Sums.mod
run -target vax-dec-vms -vax-macro32 -build Sums.mod -o bin/deep/Sums.exe
echo "a file" >work/plain
run -target vax-dec-vms -o plain/Sums Sums.mod
rm work/plain
run -target vax-dec-vms -o made/Sums -output-dir made Sums.mod
rm -rf work/made
mkdir work/bin
run -target vax-dec-vms -o bin/Sums Sums.mod
rm -rf work
. ../../testresult.sh
