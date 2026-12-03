#!/bin/sh
. ../../testenv.sh
# Phase 12 step 1: -link, -static and -verbose (voc's LDFLAGS/LDLIBS, -M and
# -V). The program calls a C function in libpocfixture.a, built here from triple-source.txt into
# "lib dir" (a space, to show each -link argument reaches clang as one word).
# Without -link the build fails; with it the program runs. -static leaves the
# executable without a program interpreter (readelf's INTERP), the default
# build has one. -verbose -verbose prints the clang commands (kept here, but
# for clang -dumpmachine; "Ongoing implementation enhancements" 18), with the
# host's triple and optimization level replaced: a clang -c for each module,
# then the link
# (-clear-library-path: rtl/llvm compiled too, not taken from poc-rtl).
# NetBSD's -Wl,-z,relro (llvm-relro) is left out, so that every host gives
# the same command.
POC_IMPORT_PATH=../../../rtl/llvm
export POC_IMPORT_PATH
exe=$(basename "$PWD")
rm -rf "lib dir"; mkdir "lib dir"
clang -x c -c triple-source.txt -o "lib dir/triple.o"
ar rc "lib dir/libpocfixture.a" "lib dir/triple.o"
ranlib "lib dir/libpocfixture.a"
: >result
echo "== without -link" >>result
poc -o "$exe" -build linkflags.mod 2>&1 | grep '^poc:' >>result
echo "== -link, -static and -verbose" >>result
poc -clear-library-path -verbose -verbose -static -link "-Llib dir" -link -lpocfixture -o "$exe" -build linkflags.mod 2>&1 \
  | grep '^clang ' | grep -v '^clang -dumpmachine' | sed -e 's/--target=[^ ]*/--target=<triple>/' -e 's/ -O[0-9sgz]/ -O<level>/' -e 's/ -Wl,-z,relro//' >>result
"./$exe" >>result 2>&1
printf 'exit=%d\n' "$?" >>result
printf 'INTERP: %s\n' "$(readelf -l "$exe" | grep -c INTERP)" >>result
echo "== -link, dynamic" >>result
poc -link "-Llib dir" -link -lpocfixture -o "$exe" -build linkflags.mod 2>&1 | grep -v '^semantic OK' >>result
"./$exe" >>result 2>&1
printf 'exit=%d\n' "$?" >>result
printf 'INTERP: %s\n' "$(readelf -l "$exe" | grep -c INTERP)" >>result
echo "== -link without an argument" >>result
poc -link >>result 2>&1
printf 'exit=%d\n' "$?" >>result
rm -rf "lib dir"
. ../../testresult.sh
