#!/bin/sh
. ../../testenv.sh
# PLAN.md, bug 35: on VAX/VMS the line Out is keeping is not lost when the
# program ends by a severe condition, a fault or LIB$STOP, in its body or
# in a coroutine, before it has written anything to SYS$OUTPUT, a file;
# a warning is left alone, and when its traceback has taken SYS$OUTPUT,
# Out's lines go to SYS$ERROR (bug 40); and when SYS$OUTPUT cannot be
# written at all, the exit handler's line goes to SYS$ERROR (see
# KeptLine.mod and guest-run.com). Built by poc -build with -link COROUTINESWITCH.OBJ, the
# switch, which guest-run.com assembles from rtl/vax/CoroutineSwitch.mar,
# and run on the guest (vax_do), with the code addresses masked
# (vax_mask). Only poc's own objects, not vax_build's two ways: MACRO's
# objects carry no line numbers, so the tracebacks differ by the way.
. ../../vaxfixture.sh
rtl=../../../rtl/vax
modules="KeptLine Args Modules Platform GarbageCollectedHeap Coroutines Out LineOutput FormattedOutput FormattedText RealDigits"
written=; symbols=; objects=
for m in $modules; do written="$written $m.mar"; symbols="$symbols $m.sym"; objects="$objects $m.obj"; done
rm -f KeptLine.com $symbols $written $objects
: >result
vax_mask=yes
vax_way=objects; vax_way_option=-vax-objects
touch vax-way.stamp
poc -target vax-dec-vms $vax_way_option -import-path $rtl -link COROUTINESWITCH.OBJ -build KeptLine.mod >>result 2>&1
echo "VAX build exit $?" >>result
vax_do guest-run.com guest-run.expected KeptLine.com $written $rtl/PocRtl.mar $rtl/CoroutineSwitch.mar
rm -f vax-way.stamp $symbols $written $objects KeptLine.com
unset vax_way vax_way_option
. ../../testresult.sh
