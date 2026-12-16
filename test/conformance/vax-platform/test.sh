#!/bin/sh
. ../../testenv.sh
# PLAN.md Phase 16 step 4 (doc/developer/vax-macro32-backend.md, section
# 15, proposals 3 to 8): rtl/vax's Platform, and Directories, which both
# runtimes have (MakePath, IsDirectory, MakeDirectory, pathSeparator; and
# MakeSubdirectory, now SubDirectory, and NameStart, Phase 17 step 1;
# FileNames' host forms and rtl/common, library item 9 step 2). poc
# -emit-macro32's output for PlatformUse.mod, rtl/vax/Platform.Mod,
# Directories.Mod and LineOutput.Mod (which Platform imports since Phase
# 17 step 3) against the reviewed expected-vax.mar,
# expected-vax-Platform.mar, expected-vax-Directories.mar and
# expected-vax-LineOutput.mar, assembled
# and run under the debugger on the VAX where the development system can
# be used (../../vaxfixture.sh). Then, for -O2 and -OC, PlatformOut built
# by the LLVM backend and run here on Unix names, which must print
# output.expected, and built for the VAX and run there on VMS names
# (vax_do, guest-run.com), which must print guest-run.expected.
. ../../vaxfixture.sh
# what the guest prints names POC's account (its user name or home), so
# this runs under POC's alone, not POC2's (tools/vax-lock.sh)
VAX_USER=poc; export VAX_USER
rtl=../../../rtl/vax
common=../../../rtl/common
rm -f PlatformOut.com
rm -rf made
: >result
# FileNames (Directories' import) is checked by running, here and in
# llvm-file-names, not as reviewed MACRO-32 (../../vaxfixture.sh)
vax_mar_unchecked=FileNames
vax_mar PlatformUse -import-path $rtl -import-path $common
# status N: the status VMS has where LLVM exits with N (design section 14,
# item 10)
status() {
  if [ "$1" = 0 ]; then echo "status: %X00000001"
  else printf 'status: %%X%08X\n' $((0x10000000 + 8 * $1 + 2))
  fi
}
# Built and run both ways, from MACRO-32 and from poc's objects (vax_build).
builds() {
for model in -O2 -OC; do
  rm -f *.sym
  poc $model -o vax-platform -build PlatformOut.mod >>result 2>&1
  echo "LLVM build $model exit $?" >>result
  : >doomed.tmp
  POC_PLATFORM_TEST='[A]:[B]' ./vax-platform . no-such-directory made/sub POC_PLATFORM_TEST >output 2>&1
  status $? >>output
  [ -f doomed.tmp ] && echo "left: doomed.tmp" >>output
  rm -rf made doomed.tmp
  cmp -s output output.expected || { echo "the LLVM backend's output, $model:" >>result; diff output.expected output >>result; }
  rm -f *.sym
  poc $model -target vax-dec-vms $vax_way_option -import-path $rtl -import-path $common -build PlatformOut.mod >>result 2>&1
  echo "VAX build $model exit $?" >>result
  vax_do guest-run.com guest-run.expected PlatformOut.com PlatformOut.mar Platform.mar Directories.mar FileNames.mar Modules.mar Out.mar \
    LineOutput.mar FormattedOutput.mar FormattedText.mar RealDigits.mar GarbageCollectedHeap.mar $rtl/PocRtl.mar
done
}
vax_build builds
rm -f output *.obj
. ../../testresult.sh
