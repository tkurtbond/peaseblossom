#!/bin/sh
. ../../testenv.sh
# A scale factor needs a digit after E or D and its sign (Oberon2.pdf
# section 3; PLAN.md bug 50).
poc -dump-tokens scale-factors.txt >result 2>&1
. ../../testresult.sh
