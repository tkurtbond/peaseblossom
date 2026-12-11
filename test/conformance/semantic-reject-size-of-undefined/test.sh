#!/bin/sh
. ../../testenv.sh
poc -check sizes.mod >result 2>&1
. ../../testresult.sh
