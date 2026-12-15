#!/bin/sh
. ../../testenv.sh
# PLAN.md, "Ongoing implementation enhancements", item 26: the Reference
# Guide's syntax appendices and the diagrams in doc/syntax must be what
# doc/syntax/tokens.ebnf and syntax.ebnf say now (tools/syntax-diagrams).
# After changing either, run tools/syntax-diagrams update.
unset POC_IMPORT_PATH POC_LIBRARY_PATH
root=../../..
rm -rf work
sh $root/tools/syntax-diagrams check $root/doc/reference-guide.md $root/doc/syntax work >result 2>&1
echo "exit $?" >>result
rm -rf work
. ../../testresult.sh
exit 0
