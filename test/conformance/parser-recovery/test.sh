#!/bin/sh
. ../../testenv.sh
# The parser's recovery (PLAN.md item 25, step 3): each of these has one
# mistake, and poc reports it once, not the cascade of messages it gave
# before - a missing ';' between declarations, between statements and
# before BEGIN, an IF with no END inside a procedure followed by another,
# a missing THEN, stray tokens in a declaration and in a statement, and
# text between procedures. With -index the module is still indexed, uses
# after the mistake among them; the check of what parsed runs silently,
# so only the parse error is reported.
: >result
run() {
  echo "== $*" >>result
  poc "$@" >>result 2>&1
  echo "exit=$?" >>result
}
for m in BetweenDeclarations BetweenStatements BeforeBegin MissingIfEnd \
         MissingThen StrayInDeclaration StrayInStatement BetweenProcedures; do
  run -check $m.mod
done
run -check -index MissingIfEnd.mod
run -check -index BetweenProcedures.mod
run -check -index StrayInStatement.mod
. ../../testresult.sh
