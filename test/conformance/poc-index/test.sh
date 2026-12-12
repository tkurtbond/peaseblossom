#!/bin/sh
. ../../testenv.sh
# poc -check -index (pocls's PLAN.md, phase B; src/driver/llvm/NameIndex.Mod):
# with -check, what each name declared in the module refers to, on
# standard output: each declaration, each use of a declared name (one
# predeclared is not written), a record's fields and type-bound
# procedures among them (Members.mod; one that overrides a base type's says
# which: PLAN.md item 25, step 2b), and the range of the module, of
# each procedure and of each record (Ranges.mod: PLAN.md item 25, step 4); a
# procedure declared forward, type-bound or not, is declared at its body,
# and its forward declaration is a use of it. Only the module named is
# recorded, not the .sym files it imports. A module with errors still has an index,
# and its messages; one that does not parse has one too, of what parsed,
# with only its parse errors (Unparsed.mod; PLAN.md item 25, step 3).
# -index is an option to -check alone.
unset POC_IMPORT_PATH
rm -rf work && mkdir work && cd work || exit 1
: >../result
poc -output-dir . -emit-interface ../Lib.mod >/dev/null 2>&1 || echo "Lib.sym not written" >>../result
run() {
  echo "== $*" >>../result
  poc "$@" >>../result 2>&1
  echo "exit=$?" >>../result
}
run -import-path . -check -index ../Index.mod
run -import-path . -check -index ../Members.mod
run -check -index ../Faulty.mod
run -check -index ../Unparsed.mod
run -check -index ../Ranges.mod
run -check -index ../Unfinished.mod
run -index -check-syntax ../Index.mod
run -import-path . -index ../Index.mod
cd .. || exit 1
rm -rf work
. ../../testresult.sh
