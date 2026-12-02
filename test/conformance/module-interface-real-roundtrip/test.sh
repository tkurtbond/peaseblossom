#!/bin/sh
. ../../testenv.sh
mkdir -p round1 round2
poc -output-dir round1 -emit-interface realconstants.mod >/dev/null
poc -output-dir round2 -emit-interface round1/realconstants.sym >/dev/null
if diff round1/realconstants.sym round2/realconstants.sym >/dev/null
then
  cat round1/realconstants.sym >result
else
  { echo "ROUND-TRIP MISMATCH:"; diff round1/realconstants.sym round2/realconstants.sym; } >result
fi
. ../../testresult.sh
