#!/bin/sh
. ../../testenv.sh
# Phase 17 step 6 (doc/developer/vax-macro32-backend.md, section 22.3,
# proposals 1, 3, 4, 5 and 8): ASTs. AstOrder shows when they are
# delivered - by $DCLAST, by a timer (Timers), while AsynchronousTraps.
# Disable holds and at Restore, not after Timers.Cancel - with event
# flags (EventFlags), and a mailbox read completed by a $QIOW from a
# timer's AST; AstTrap traps at AST level. POCRTL, the generated modules
# they and VMSLIB need (VMSDEF) and VMSLIB are built, then the programs
# against them; where the VAX development system can be used,
# guest-run.com builds and runs them there.
. ../../vaxfixture.sh
vms=../../../rtl/vax/vms
vmslib=../../../rtl/vax/vmslib
rtl=../../../rtl/vax
common=../../../rtl/common
: >result
# Built and run both ways, from MACRO-32 and from poc's objects (vax_build).
builds() {
rm -rf work
mkdir work
generated="CLIDEF CLIMSGDEF IODEF LIBDEF LIB_ROUTINES LNMDEF RMSDEF SSDEF STARLET STR_ROUTINES"
modules=$(cd $vmslib && LC_ALL=C ls *.Mod)
(cd work && poc -target vax-dec-vms $vax_way_option -output-dir libs -link 'SYS$SYSTEM:SYS.STB/SELECTIVE_SEARCH' -library POCRTL $(LC_ALL=C ls ../$rtl/*.Mod) $(LC_ALL=C ls ../$common/*.Mod) ../$rtl/PocRtl.mar ../$rtl/CoroutineSwitch.mar) >work/out 2>&1 \
  || cat work/out >>result
(cd work && poc -target vax-dec-vms $vax_way_option -output-dir libs -library-path libs -library VMSDEF \
  $(for m in $generated; do echo ../$vms/$m.Mod; done)) >work/out 2>&1 || cat work/out >>result
(cd work && poc -target vax-dec-vms $vax_way_option -output-dir libs -library-path libs -library VMSLIB \
  $(for m in $modules; do echo ../$vmslib/$m; done)) >>result 2>&1
echo "VMSLIB exit $?" >>result
programs="AstOrder AstTrap"
for p in $programs; do
  cp $p.mod work/
  (cd work && poc -target vax-dec-vms $vax_way_option -library-path libs -o $p -build $p.mod) >>result 2>&1
  echo "VAX build $p exit $?" >>result
done
lib=work/libs/vax-dec-vms/O2
vax_do guest-run.com guest-run.expected $lib/*.mar $lib/*.obj $lib/*_build.com $lib/*_setup.com \
  $(for p in $programs; do echo work/$p.mar work/$p.com; done)
}
vax_build builds
rm -rf work
. ../../testresult.sh
