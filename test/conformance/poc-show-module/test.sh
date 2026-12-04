#!/bin/sh
. ../../testenv.sh
# poc -show-module <name> (PLAN.md "Ongoing implementation enhancements"
# 19; voc's showdef): a module by its name, from a library on the library
# path first, then its source in the current directory or on the import
# path, then a .sym there, printed as -show-interface prints a source file's
# interface: only what is exported, a procedure's heading once. Nothing is
# written. A name that is not a module's, or none, is refused; a module not
# found is explained; a file declaring another module, or with errors, is
# reported. The name's case does not matter: with no file spelt as it is,
# poc takes the first file whose name is the module's but for case, in the
# same order, and shows the module by its own name.
unset POC_IMPORT_PATH
rm -rf work && mkdir work && cd work || exit 1
: >../result
poc -output-dir lib -no-shared-library -library greeting ../lib/Greeting.Mod >/dev/null 2>&1 ||
  echo "library not built" >>../result
show() {
  echo "== $*" >>../result
  poc "$@" >>../result 2>&1
  echo "exit=$?" >>../result
}
show -library-path lib -import-path ../src -show-module Greeting
show -import-path ../src -show-module Greeting
show -import-path .. -show-module Shapes
show -library-path lib -import-path ../src -show-module greeting
show -import-path ../src -show-module GREETING
show -import-path .. -show-module sHaPeS
show -target vax-dec-vms -import-path .. -show-module Shapes
echo "files written: $(ls | grep -v '^lib$' | wc -l | tr -d ' ')" >>../result
poc -compile -import-path .. ../Shapes.Mod >/dev/null 2>&1
rm -f Shapes.ll Shapes.o
show -show-module Shapes
show -show-module shapes
show -import-path .. -show-module Wrong
show -import-path .. -show-module wrong
show -import-path .. -show-module Faulty
show -show-module Shapes.Mod
show -show-module
echo "== -show-module Missing" >>../result
poc -show-module Missing 2>&1 | grep -v 'no library' >>../result
cd .. || exit 1
rm -rf work
. ../../testresult.sh
