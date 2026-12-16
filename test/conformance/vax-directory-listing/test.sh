#!/bin/sh
. ../../testenv.sh
# Library item 9 step 4 (doc/research/file-name-operations-survey.md,
# 5.7): Directories' listing on VMS. DirectoriesUse.mod, the same program
# as llvm-directory-listing's, built for the VAX for -O2 and -OC, both
# ways (vax_build), and run on the guest (vax_do, guest-run.com), which
# makes the tree it lists and deletes it after; it must print
# guest-run.expected.
. ../../vaxfixture.sh
rtl=../../../rtl/vax
common=../../../rtl/common
rm -f DirectoriesUse.com
: >result
builds() {
for model in -O2 -OC; do
  rm -f *.sym
  poc $model -target vax-dec-vms $vax_way_option -import-path $rtl -import-path $common -build DirectoriesUse.mod >>result 2>&1
  echo "VAX build $model exit $?" >>result
  vax_do guest-run.com guest-run.expected DirectoriesUse.com DirectoriesUse.mar Directories.mar FileNames.mar Platform.mar Out.mar \
    LineOutput.mar FormattedOutput.mar FormattedText.mar RealDigits.mar $rtl/PocRtl.mar
done
}
vax_build builds
rm -f *.obj
. ../../testresult.sh
