#!/bin/sh
. ../../testenv.sh
# PLAN.md, "Ongoing implementation enhancements", 21, candidate C: a
# longword DIV or MOD by a constant power of two is ASHL #-k or BICL3 in
# line (VaxCodeGenerator.LongDivModByPowerOfTwo; the design,
# doc/developer/vax-macro32-backend.md, section 8, "DIV and MOD"), for a
# signed longword and a CARD32, floored as the other DIVs and MODs are:
# dividends at both limits, negative ones, divisors 1 to 2^30 (2^31 for a
# CARD32), and the two-operand form. Its MACRO-32 under -O2, where
# LONGINT is a longword, must be the reviewed expected-vax.mar, and the
# program built for the VAX under -O2 and -OC (where LONGINT is a
# quadword, QuadDivModByPowerOfTwo's) must print on the guest what the
# LLVM backend's prints, output.expected.
. ../../vaxfixture.sh
rtl=../../../rtl/vax
written="longworddivmod.mar FormattedOutput.mar FormattedText.mar LineOutput.mar Out.mar RealDigits.mar"
: >result
rm -f *.sym longworddivmod.com
poc -O2 -target vax-dec-vms -import-path $rtl -emit-macro32 longworddivmod.mod >>result 2>&1
echo "VAX MACRO-32 exit $?" >>result
vax_compare longworddivmod.mar expected-vax.mar
builds() {
for model in -O2 -OC; do
  rm -f *.sym
  poc $model -o vax-longword-divmod -build longworddivmod.mod >>result 2>&1
  echo "LLVM build $model exit $?" >>result
  ./vax-longword-divmod >output 2>&1
  cmp -s output output.expected || { echo "the LLVM backend's output, $model:" >>result; diff output.expected output >>result; }
  rm -f *.sym
  poc $model -target vax-dec-vms $vax_way_option -import-path $rtl -build longworddivmod.mod >>result 2>&1
  echo "VAX build $model exit $?" >>result
  { echo "build status: %X10000001"; cat output.expected; echo "run status: %X00000001"; } >guest-run.expected
  vax_do guest-run.com guest-run.expected longworddivmod.com $written $rtl/PocRtl.mar
done
}
vax_build builds
rm -f *.sym *.obj $written longworddivmod.com output guest-run.expected vax-longword-divmod
. ../../testresult.sh
