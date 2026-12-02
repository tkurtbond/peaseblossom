#!/bin/sh
. ../../testenv.sh
poc -emit-interface realconstants.mod >/dev/null
cp realconstants.sym result
. ../../testresult.sh
