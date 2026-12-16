#!/bin/sh
. ../../testenv.sh
# The collector's settings from logical names on VAX/VMS (PLAN.md,
# "Ongoing implementation enhancements", 29): llvm-gc-environment's
# program, built by poc -build in work/ from the runtime's sources and run
# on the guest (vax_do) with the names guest-run.com defines, both ways
# (vax_build).
. ../../vaxfixture.sh
rtl=../../../../rtl/vax
modules="gcenvironment GarbageCollectedHeap LineOutput Platform Modules RealDigits FormattedText FormattedOutput Out"
written=
for m in $modules; do written="$written work/$m.mar"; done
: >result
builds() {
rm -rf work
mkdir work
cp ../llvm-gc-environment/gcenvironment.mod work/
(cd work && poc -target vax-dec-vms $vax_way_option -import-path $rtl -build gcenvironment.mod) >>result 2>&1
echo "VAX build exit $?" >>result
vax_do guest-run.com guest-run.expected work/gcenvironment.com $written ../../../rtl/vax/PocRtl.mar
}
vax_build builds
rm -rf work
. ../../testresult.sh
