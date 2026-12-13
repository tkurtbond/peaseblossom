# Concatenation operators: what other languages do (Phase 19, candidate 8)

Written 2026-12-13 for Phase 19 candidate 8 (`PLAN.md`): `+` concatenates
strings, each piece stopping at its 0X; `++` concatenates arrays, copying
every element. The candidate asked for a survey of other dialects before
anything is decided. This note says what each source *does*, from its
definition, its source, or a probe, and ends with what poc does today
(probed) and a proposal for each open question. Nothing here changes poc.

## 1. The questions

1. Is there a concatenation operator, spelled how, and on what: string
   constants only, character arrays, a string type of its own, arrays in
   general?
2. Where may its result appear (a constant, the right side of an
   assignment, any expression), and where does a non-constant result live?
3. What happens when the result is too long for its destination: a trap,
   truncation, or a compile-time error?
4. What a character operand is: a constant only, or a `CHAR` variable too.
   And a character array without a 0X: a trap, or read to its end?
5. Aliasing: `s := t + s`, where the destination is also a later operand.
6. Does any language have both a string and an array concatenation, and
   how does it tell them apart on character arrays?

## 2. What the language definitions say

| Source (local file) | Says |
|---|---|
| Oberon-2 (`Oberon2.pdf`), Oberon-07 (`Oberon-2012/Oberon07.Report.pdf`, rev. 2016), the revised Oberon-2 of 2020, Oakwood | No concatenation operator. Oakwood's `Strings.Insert`/`Append` (§1.2.6.1) **truncate** "so that dst is always terminated with a 0X". |
| Component Pascal (`Component-Pascal-Report.pdf`) §8.2.4, §6.6, §8.1, App. A | **`+`, "string concatenation"**, on operands of *string types*: a string constant, or `a$`, "the null terminated string contained in" a character array; **`$` is applied implicitly to an operand of `+`**, a relation, `LONG` or `SHORT`. `a$` "leads to a run-time error if `a` does not contain a 0X". The result has type `String` (or `Shortstring`): assignable to a character array, with "**a run-time error if m >= LEN(v)**" (§9.1, 3), and array compatible with an open `ARRAY OF CHAR` formal (App. A, 3), so it is a general expression. A one-character string and a character constant (`41X`) are interchangeable (§3, 4); a `CHAR` *variable* is not a string. No array concatenation. |
| Active Oberon / ETH Oberon 2019 (`Active-OberonLanguageReport.pdf`) | **No string concatenation**; the expression table (§10) gives `+` on numbers and sets only. `+` on *math arrays* (`ARRAY [*] OF T`) is **element-wise addition** (`FoxArrayBase.Mod`'s `OPERATOR "+"`), and a module may overload operators (`OPERATOR "+"*`). |
| Oberon+ (`oberon-lang/specification`, local clone `66b31f3`, 2026-03-02) "String operators" | **`+`, "concatenation"**, on "string types (literals as well as char or wchar arrays)"; a `CHAR` with a `WCHAR` string gives a `WCHAR` string. Assignment of a `CHAR` array halts "if `LEN(v) <= STRLEN(e)` or `e` is not terminated by 0X" (§9.2, 4). No array concatenation. |
| ISO Modula-2 (10514-1:1996, through Schönhacker and Pronk's companion article, `ISO-IEC-10514-1-...-additions.pdf`, §2.5) | **`+` on string literals only**, in constant expressions: `CONST M2 = "Modula" + 55C + "2 is a Standard now";`; "concatenation is not defined for the type CHAR and not available for string variables". The `Strings` module's `Concat`/`Append` **truncate** (gm2's ISO `Strings.def`). PIM Modula-2 has none. |
| Modula-3 (`m3-defn-complete.pdf`) §2.6.14 | **`&`** on `TEXT`, a heap reference type, "as defined by `Text.Cat`", legal in constant expressions (§2.6.15). Not on arrays. (`AND` is a word in Modula-3, so `&` was free.) |
| Ada (ARM 4.5.3) | **`&`** on any one-dimensional array type, and on an element with an array. `String` is an array of `Character` with **no terminator**, so string and array concatenation are one operation. Assigning a result of the wrong length, longer *or* shorter, raises `Constraint_Error`. |

## 3. What the implementations do

Each was read in its source or probed on atla (2026-12-13), or both.

**voc 5.4.3** (probed). `CONST s = "ab" + "cd"` and `c := a + b` of two
`ARRAY 10 OF CHAR`: "operand type inapplicable to + [err 105]". None.

**obc 3.3** (probed). Both refused: "the operands of + must be both
numeric or both sets". None.

**oo2c 2.2.2** (probed; `src/OOC/IR.Mod`, `NewConcat`). **`+` folds string
and character constants**: `CONST s = "ab" + "cd" + 41X` prints `abcdA`.
Non-constant operands must be its predeclared `STRING`, an immutable heap
object (`Object.String`), and the result is one too. A character array
operand is refused ("Invalid type for operator").

**BlackBox 2.0-a1** (`Dev/Mod/CPB.odc`, read). Component Pascal's `+` is a
general expression, and the compiler shows how to make one cheaply
(`CheckBuffering`, `Overlap`, `GetStaticLength`, `GetMaxLength`):

- Constant operands are folded, and `"" + x` is `x`.
- An assignment `left := a + b + ...` is evaluated **straight into `left`,
  with no temporary**, unless `left` may overlap an operand *after the
  first* (`Overlap(left, n.right)`). So `s := s + t` (append) is in
  place, and `s := t + s` gets a temporary.
- A temporary, when needed (an overlap, or an actual parameter), is a
  **stack array** of the result's static maximum length (each operand's
  `LEN - 1`, or the destination's or `IN` formal's, whichever is less)
  when every operand has a fixed length. If an operand is an open array,
  it is a **heap array** (`NEW`) of the maximum length worked out at run
  time.
- `LEN` of a `+` expression is the sum of its operands' lengths.

**OfrontPlus** (`Mod/OfrontOPB.cp`, read, not probed). Takes BlackBox's
`+` in its Component Pascal mode (`-C`) and its `-3` mode, and refuses it
(err 105) in its Oberon, Oberon-2 and Oberon-07 modes.

**Oberon+** (`ObxValidator.cpp`, `ObxEvaluator.cpp`, `runtime/OBX.Runtime.c`,
read). Constants fold, characters included. A non-constant `+` is compiled
only with `OBX_BBOX` (BlackBox compatibility), which all three shipped
compilers define (`OBNLC.pro`, `OBXLJ.pro`, `OBXMC.pro`): `OBX$StrJoin`
reads each operand to its 0X (`strlen`) and returns a **heap** array of
exactly the joined length plus 0X, which the assignment then copies (and
halts if too long).

**A2** (`oberon-a2/source/FoxSemanticChecker.Mod`, `Strings.Mod`, read).
`+` on two strings is "operator not defined". The library has
`Strings.Concat` (whose comment writes the operation `s := s1 || s2`;
**index trap** if `s` is too short), `ConcatX` and `AppendX` (**truncate**),
and `ConcatToNew` (heap). `Concat` copies the second operand first, so
`Concat(t, s, s)` is safe.

**GNU Modula-2, gcc 16.2.1** (probed, `-fiso`). `CONST s = "Modula" +
"-2"` works. `"Modula" + 55C + "2"`, the standard's own example, is refused
("the operands to a binary constant expression have different types"), and
`a + b` of two character array variables **crashes the compiler**
(segmentation fault in `cc1gm2`) instead of giving a diagnostic.

**Free Pascal 3.2.3** (probed, `{$mode objfpc}{$modeswitch
arrayoperators}`). `+` on strings. Into a `string[5]`, `'abc' + 'defg'`
**silently truncates** to `abcde`. A **fixed** `array[0..3] of char`
holding `'ab'#0'c'` is read **to its `#0`** (`z + 'X'` has length 3). With
`arrayoperators` (Delphi's since XE7), `+` also **concatenates dynamic
arrays**, every element: `[1, 2] + [3]` is `1 2 3`, and a dynamic `array
of char` holding `a #0 b` plus `c` has length 4. So **the same `+` stops
at a 0 for one kind of character array and copies every element of
another**, decided by how the operands were declared. That is the
ambiguity candidate 8 avoids with two operators.

**GNAT 16** (probed). `&` on an integer array, with an element too
(`A & B & 4`); a `String` with `ASCII.NUL` inside keeps it (`"ab" & NUL &
"c"` has length 4). `S := "abc" & "de"` into a `String (1 .. 4)` is a
compile-time warning and a run-time `Constraint_Error`.

## 4. What the survey shows

1. **`+` is the Oberon family's string concatenation.** Component Pascal,
   BlackBox, OfrontPlus's CP mode, Oberon+ and oo2c use it, and so do ISO
   Modula-2 (constants only) and Pascal. Nobody in the family uses `&`
   (Oberon's AND) or `||`. Modula-3's and Ada's `&` work because their AND
   is a word.
2. **No Oberon dialect concatenates arrays.** Ada does, with the same `&`
   as strings, which is safe only because its strings have no
   terminator. Free Pascal does, with the same `+` as strings, and gets
   exactly the ambiguity in question 6. Haskell, Erlang and Elixir spell
   list append `++`.
3. **The one conflict with `+` is element-wise array arithmetic**, which
   Active Oberon has for math arrays. poc has no math arrays.
4. **Where the result may appear**: constants only (ISO Modula-2, oo2c for
   arrays), or any expression (Component Pascal, Oberon+). Those that
   allow any expression make a temporary: on the stack when the length
   is static and on the heap otherwise (BlackBox), or always on the heap
   (Oberon+).
5. **Too long**: the *operators* trap (Component Pascal, Oberon+, Ada) or
   truncate (Free Pascal's short strings). The *library procedures* mostly
   truncate (Oakwood, ISO `Strings`, A2's `X` variants), and A2's plain
   `Concat` traps.
6. **Characters**: a character *constant* is a one-character string
   everywhere (Component Pascal, oo2c, Oberon+, ISO's text). A `CHAR`
   *variable* is an operand nowhere in the family (Ada allows any element).
7. **Unterminated arrays**: Component Pascal traps (`a$`), Oberon+ halts
   on assignment, and Free Pascal and Oberon+'s `StrJoin` read to the 0
   with no bound.
8. **Aliasing** is solved, not refused: BlackBox evaluates in place unless
   the destination may overlap an operand after the first, and then uses a
   temporary. A2's `Concat` orders its copies to allow it.

## 5. What poc does today (probed, 0.20.0)

`CONST s = "ab" + "cd"`: "operands must both be numeric or both SET: a
string constant and a string constant". `c := a + b` of two `ARRAY 10 OF
CHAR`: the same error. `c := a ++ b`: "expected an expression" (`++`
lexes as two `+`, and a sign cannot follow an operator). So both symbols
are free: no valid program changes meaning.

Things already in poc that the work can reuse:

- `COPY` reads a source without a 0X to its end and always terminates
  (`language-extensions.md`, "What traps, and what does not"). An
  open-array assignment that is too long traps 9 (A21).
- Record and array literals get a fixed-size stack slot in the
  function's entry block, on LLVM.
- An open-array value parameter's copy is a run-time-length `alloca` on
  LLVM and an SP adjustment on the VAX, made on entry only.
- The heap and collector. `Strings.Append`/`Insert` (Oakwood) truncate,
  and `OutStr` builds strings.

## 6. Proposal

Adopted whole by the user 2026-12-13 (`PLAN.md`, Phase 19 candidate 8); numbered for reference.

**C1. Symbols: `+` for strings, `++` for arrays**, as candidate 8 now
says. The survey supports `+` (point 4.1) and shows the need for a second
operator (point 4.2, Free Pascal). The cost is point 4.3, which does not
apply to poc.

**C2. The operands of `+`.** A string constant, a character constant
(`41X`, `"a"`), and an array of `CHAR` of any length, fixed or open, read
to its first 0X. A character array with no 0X is **read to its end**, as
`COPY` and poc's string comparison read it, not trapped as in Component
Pascal. **No `CHAR` variables** at first: no dialect in the family takes
them, and adding them later breaks nothing. The result is a string, not an
array: it cannot be a `++` operand or a variable, and `LEN` of it is an
error at first.

**C3. Where the result may appear: all three tiers, built in order**:
(a) constants, (b) the right side of an assignment, then (c) a value or
`x-` `ARRAY OF CHAR` actual, a comparison operand, and a `COPY` source.
Use BlackBox's scheme for (c): a stack temporary of the static maximum
length (in the entry block, as a literal's) when every operand is fixed,
and a **heap** temporary when one is open. That uses the collector poc
already has and needs no `stacksave` in loops, so (c) does not have to
wait for candidate 6.

**C4. Too long: trap 9**, as an open-array assignment that is too long.
Truncation stays with `COPY`, so `COPY(a + b, s)` truncates once tier (c)
exists. An all-constant result too long for a fixed destination is the
compile-time error a long string constant already gets.

**C5. Aliasing: BlackBox's rule.** Evaluate straight into the destination
unless it may overlap an operand after the first, and then through a
temporary. `s := s + t` is in place. Nothing is refused.

**C6. The operands of `++`**: two arrays, fixed or open, of the same
element type, joined along the first dimension. The result is an `ARRAY
m+n OF T` when both are fixed, under A21 unchanged (a compile-time error,
or trap 9 from an open source), and of a run-time length otherwise, with
C3's temporaries. **No string constants as `++` operands** at first:
indexed, one is an `ARRAY m+1 OF CHAR`, so `"ab" ++ "cd"` would hold a 0X
in the middle, and nothing in the survey says what a user would expect. A
named structured constant, or `+`, serves instead. No single elements
(Ada's `A & 4`) at first. `++` on structured constants folds.

**C7. `-strict`** rejects both operators, and the `.sym` file needs no
change: a folded constant is a string or a structured constant it already
writes.

## 7. Sources

Local: `Oberon2.pdf` and its extracts; `Oberon-2012/Oberon07.Report.pdf`;
`Oberon-2-2020/The-Revised-Oberon2-Programming-Language.pdf`;
`oakwood-guidelines.pdf`; `Component-Pascal-Report.pdf`;
`Active-OberonLanguageReport.pdf` (2019); `Modula-3/m3-defn-complete.pdf`;
`Modula-2/ISO-IEC-10514-1-the-standard-for-Modula-2-changes-clarifications-and-additions.pdf`
and `gm2-16.2.0.pdf`, all under `~/Reference/Computer/Languages/`. Source
clones under `/usr/local/sw/src/lang/Oberon/`: `bbcp` (BlackBox 2.0-a1),
`OberonPlus` (`8e53000`, and `specification` `66b31f3`), `OfrontPlus`
(`c78c5f85`), `oberon-a2`, `oo2c`. Probes on atla with voc 5.4.3, obc 3.3,
oo2c 2.2.2, gm2 (gcc 16.2.1), fpc 3.2.3, GNAT 16 and poc 0.20.0.
