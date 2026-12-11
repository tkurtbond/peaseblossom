#!/bin/sh
. ../../testenv.sh
poc -check direct.mod >result 2>&1
poc -check pointers.mod >>result 2>&1
. ../../testresult.sh
