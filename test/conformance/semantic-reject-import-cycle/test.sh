#!/bin/sh
. ../../testenv.sh
# An import cycle among source modules is reported as a cycle, at the import
# that closes it, with the path of imports ("Ongoing bug fixing" 38 in
# PLAN.md); it used to be "unknown imported module". ThreeC imports a diamond
# (Diamond, Left, Right, Bottom) before closing its cycle, which is no cycle:
# Bottom and Left are imported twice. A module importing itself keeps the
# checker's own error. Everything poc writes goes to out, made afresh each
# time, since a library's directory is named by the host's triple.
: >result
for command in "-compile Diamond.mod" "-build Self.mod" "-build Two.mod" \
    "-build TwoBack.mod" "-build ThreeA.mod" "-build ThreeB.mod" \
    "-target vax-dec-vms -build ThreeA.mod" \
    "-library two Two.mod TwoBack.mod" \
    "-library three ThreeC.mod ThreeB.mod ThreeA.mod Diamond.mod Left.mod Right.mod Bottom.mod"
do
  rm -rf out
  echo "== poc $command" >>result
  poc -output-dir out $command >>result 2>&1
  echo "exit $?" >>result
done
rm -rf out
. ../../testresult.sh
