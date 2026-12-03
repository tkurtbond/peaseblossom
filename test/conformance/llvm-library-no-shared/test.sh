#!/bin/sh
. ../../testenv.sh
# doc/developer/static-only-libraries.md: -no-shared-library goes with
# -library, before the command or after the file, and the manifest says so
# in a line of its own, which a later poc can read: a program links the
# library. Without the option there is no such line. Any other command
# refuses the option; for vax-dec-vms, fixture poc-vax-target-llvm-options.
# With it there is an archive and no shared library (OpenBSD's name is
# masked), and a rebuild deletes the shared library an earlier one left.
# A shared link that fails says the option exists; with the option that
# link is not made, so a bad -link is not found. A library with a shared
# library cannot need one without, whose code it would hold a copy of; the
# reverse is fine. An install copies only the files there are, deletes the
# shared library of a copy installed before, and a program links from it.
# -shared-libraries links such a library's archive, with a warning, beside a
# shared poc-rtl, so the program needs no libgreet at run time: the link
# names the archive by path, with no -L, -l or run-time search path. An LTO
# archive still gets -flto, the link being shared or not. A -g copy, with a
# manifest of its own, takes the option as the plain one does.
unset POC_IMPORT_PATH
triple=$(clang -dumpmachine)
manifest() { grep -c '^no-shared$' "$1/$triple/O2/greet.library"; }
files() {
  ls "$1/$triple/O2" | grep '^libgreet' | sed 's/\.so\.0\.0$/.so/' | LC_ALL=C sort >>../result
}
rm -rf work && mkdir work && cd work || exit 1
: >../result
echo "== before the command" >>../result
poc -output-dir before -no-shared-library -library greet ../Greet.Mod >>../result 2>&1
echo "exit=$?" >>../result
manifest before >>../result
echo "== after the file" >>../result
poc -output-dir after -library greet ../Greet.Mod -no-shared-library >>../result 2>&1
echo "exit=$?" >>../result
manifest after >>../result
echo "== without it" >>../result
poc -output-dir without -library greet ../Greet.Mod >>../result 2>&1
echo "exit=$?" >>../result
manifest without >>../result
echo "== the files" >>../result
files before
files after
files without
echo "== rebuilt without the shared library" >>../result
poc -output-dir without -no-shared-library -library greet ../Greet.Mod >>../result 2>&1
echo "exit=$?" >>../result
files without
echo "== a shared link that fails" >>../result
# only poc's own lines: the linker's differ from host to host
poc -output-dir bad -link -lnosuchlibrary -library greet ../Greet.Mod 2>&1 | grep '^poc:' >>../result
echo "== the same with the option" >>../result
poc -output-dir bad -link -lnosuchlibrary -no-shared-library -library greet ../Greet.Mod >>../result 2>&1
echo "exit=$?" >>../result
echo "== a shared library needing an archive" >>../result
poc -library-path before -output-dir needs -library uses ../Uses.Mod >>../result 2>&1
echo "exit=$?" >>../result
echo "library files: $(ls needs/$triple/O2 | grep -c -E '^libuses|^uses\.library')" >>../result
echo "== an archive needing an archive" >>../result
poc -library-path before -output-dir needs -no-shared-library -library uses ../Uses.Mod >>../result 2>&1
echo "exit=$?" >>../result
echo "== an archive needing a shared library" >>../result
poc -output-dir both -library greet ../Greet.Mod >>../result 2>&1
poc -library-path both -output-dir needs2 -no-shared-library -library uses ../Uses.Mod >>../result 2>&1
echo "exit=$?" >>../result
echo "== installed" >>../result
install() {
  poc -library-path "$1" -output-dir inst -install-library greet 2>&1 | sed "s|$triple|<triple>|" >>../result
  files inst
}
install before
echo "-- over one with a shared library" >>../result
install both
install before
poc -library-path inst -o installed -build ../main.mod >>../result 2>&1
echo "exit=$?" >>../result
./installed >>../result 2>&1
echo "== -shared-libraries" >>../result
# the shared libraries of ours the program asks for at run time
needed() {
  readelf -d "$1" | grep NEEDED | grep -E -o 'lib(greet|uses|poc-rtl)[^]]*' |
    sed 's/\.so\.0\.0$/.so/' | LC_ALL=C sort >>../result
}
poc -library-path before -shared-libraries -o shared -build ../main.mod >>../result 2>&1
echo "exit=$?" >>../result
./shared >>../result 2>&1
needed shared
echo "-- how the archive is named" >>../result
link=$(poc -verbose -verbose -library-path before -shared-libraries -o named -build ../main.mod 2>&1 | grep -F -e "-o 'named'")
echo "by path: $(echo "$link" | grep -c "before/$triple/O2/libgreet\.a")" >>../result
echo "-lgreet: $(echo "$link" | grep -c -e '-lgreet')" >>../result
echo "search paths: $(echo "$link" | grep -c -E "(-L|rpath,)[^ ]*before")" >>../result
echo "-- with a library that has one, no warning" >>../result
poc -library-path both -shared-libraries -o shared2 -build ../main.mod >>../result 2>&1
echo "exit=$?" >>../result
./shared2 >>../result 2>&1
needed shared2
echo "-- two archives, each warned of" >>../result
poc -library-path before -library-path needs -shared-libraries -o shared3 -build ../twice.mod >>../result 2>&1
echo "exit=$?" >>../result
./shared3 >>../result 2>&1
needed shared3
echo "== -lto" >>../result
poc -lto -output-dir lto -no-shared-library -library greet ../Greet.Mod >>../result 2>&1
echo "exit=$?" >>../result
grep -c '^lto$' "lto/$triple/O2/greet.library" >>../result
poc -library-path lto -o ltoStatic -build ../main.mod >>../result 2>&1
echo "exit=$?" >>../result
./ltoStatic >>../result 2>&1
poc -library-path lto -shared-libraries -o ltoShared -build ../main.mod >>../result 2>&1
echo "exit=$?" >>../result
./ltoShared >>../result 2>&1
echo "== -g" >>../result
poc -g -output-dir debug -no-shared-library -library greet ../Greet.Mod >>../result 2>&1
echo "exit=$?" >>../result
grep -c '^no-shared$' "debug/$triple/O2-g/greet.library" >>../result
ls "debug/$triple/O2-g" | grep '^libgreet' | sed 's/\.so\.0\.0$/.so/' | LC_ALL=C sort >>../result
poc -g -library-path debug -o debugged -build ../main.mod >>../result 2>&1
echo "exit=$?" >>../result
./debugged >>../result 2>&1
echo "== a program reads the manifest" >>../result
poc -library-path before -o main -build ../main.mod >>../result 2>&1
echo "exit=$?" >>../result
./main >>../result 2>&1
echo "== other commands" >>../result
for command in "-build ../main.mod" "-compile ../main.mod" "-check ../main.mod" "../main.mod"; do
  echo "-- $command" >>../result
  poc -library-path before -no-shared-library $command >>../result 2>&1
  echo "exit=$?" >>../result
done
cd .. || exit 1
rm -rf work
. ../../testresult.sh
