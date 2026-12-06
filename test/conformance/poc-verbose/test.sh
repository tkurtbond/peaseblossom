#!/bin/sh
. ../../testenv.sh
# "Ongoing implementation enhancements" 18 (the user, 2026-12-03): poc
# -verbose names each Oberon source and .sym file poc reads or writes, on
# standard error, every read included (a module named on the command line
# is read once, to bring its .sym up to date, and kept to compile it:
# "Ongoing bug fixing", 44); -verbose -verbose
# also prints each command poc runs, before running it, the helpers' (clang
# -dumpmachine and nm here) included. -check only reads, a .sym -compile
# wrote. The VAX target takes
# -verbose too. The host's triple, optimization level and CPU, and the
# scratch file's name, are replaced, so that every host gives the same
# lines. Nothing comes from a library or the import path.
unset POC_IMPORT_PATH POC_LIBRARY_PATH
mask() {
  sed -e 's/--target=[^ ]*/--target=<triple>/' -e 's/ -O[0-9sgz]/ -O<level>/' -e 's/ -march=[^ ]*//' \
      -e 's|/tmp/poc-[a-z-]*[0-9][0-9]*|<scratch>|'
}
clean() { rm -f Greeting.sym VerboseUse.sym Greeting.ll VerboseUse.ll Greeting.o VerboseUse.o \
  GREETING.MAR GREETING.SYM Greeting.mar; }
clean
: >result
echo "== -verbose -compile" >>result
poc -clear-library-path -verbose -compile Greeting.mod VerboseUse.mod >>result 2>&1
printf 'exit=%d\n' "$?" >>result
echo "== -verbose -check, with Greeting.sym" >>result
poc -clear-library-path -verbose -check VerboseUse.mod >>result 2>&1
printf 'exit=%d\n' "$?" >>result
clean
echo "== -verbose -verbose -compile" >>result
poc -clear-library-path -verbose -verbose -compile Greeting.mod VerboseUse.mod 2>&1 | mask >>result
clean
echo "== -target vax-dec-vms -verbose -emit-macro32" >>result
poc -clear-library-path -target vax-dec-vms -verbose -emit-macro32 Greeting.mod >>result 2>&1
printf 'exit=%d\n' "$?" >>result
echo "written: $(ls | grep -v -e '\.mod$' -e '^expected$' -e '^result$' -e '^test\.sh$' | LC_ALL=C sort | tr '\n' ' ')" >>result
clean
. ../../testresult.sh
