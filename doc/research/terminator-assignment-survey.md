# Assigning a character array by its terminator (Phase 19, candidate 3)

Written 2026-12-13 for `PLAN.md` Phase 19 candidate 3 ("the
terminator-based `ARRAY OF CHAR` assignment rule"; `000-todo.org`,
"Reconsider the terminator-based rule"). It builds on the Phase 11 survey
for A21, `array-assignment-survey.md` (2026-09-21), and does not repeat
it. Instead it adds the sources that survey could not read, corrects one
of its readings, probes every compiler we have again, and checks how the
rule would fit with candidates 8 (`+`, C1-C7) and 1 (slices, S1-S9), both
adopted 2026-12-13. Each claim cites a definition, a source, or a probe.
The survey ends with what poc does today (probed) and a proposal.
Nothing here changes poc.

## 1. The questions

1. Should a character array assigned to another be copied up to its 0X
   (the terminator rule) instead of whole (voc's rule, A21)? And should
   that **replace** voc's rule for `CHAR` arrays, or **sit beside** it,
   and if beside it, how does a program choose between them?
2. What happens to a source with no 0X: a trap (Component Pascal,
   Oberon+), or the source read to its end (`COPY`, and C2 for `+`)?
3. May an open array be a target, and may a string constant be assigned
   to an open `ARRAY OF CHAR` (Active Oberon rule 7, Oberon+ (5))?
4. What would existing programs see change? The two rules differ in what
   they copy after the 0X.
5. How does the rule meet `+` (C2 already reads a character array to its
   0X, C4 traps a result that is too long) and slices (S4 already gives a
   string source a terminator rule)?
6. What would it cost in the front end and in each back end?

## 2. What the language definitions say

A21's survey has the table. Two rows needed a closer reading.

**Component Pascal applies the rule to strings only, and a character
array becomes a string only through `$`.** §6.6 says a value of a string
type is "terminated by a null character (0X)". §8.1 defines the
selector: "If a designates an array of character type, then `a$` denotes
the null terminated string contained in a. It leads to a run-time error
if a does not contain a 0X character. The `$` selector is applied
implicitly if a is used as an operand of the concatenation operator (Ch.
8.2.4), a relational operator (Ch. 8.2.5), or one of the predeclared
procedures LONG and SHORT." Assignment is not on that list. Appendix A,
"Assignment compatible", rule 1 allows equal types that are not open
arrays; rule 6 allows "Tv is an array of CHAR, Te is String or
Shortstring, and LEN(e) < LEN(v)". §9.1(3) then copies the `m`
characters and a 0X, and "it leads to a run-time error if m >= LEN(v)".
So in Component Pascal `small := buf` is a compile-time error when the
two arrays differ in length, and `small := buf$` copies by the
terminator. A21's survey read "String" as including "a character array
holding a 0X-terminated string". That is true only of `buf$`. BlackBox's
checker (section 3) confirms it.

**Oberon+ applies it to bare arrays.** Specification §9.2 (local copy,
`specification/The_Programming_Language_Oberon+.adoc`, line 792): "(4) if
Tv and Te are open or non-open CHAR arrays, `v[i]` becomes `e[i]` for
`i = 0..STRLEN(e)`; if `LEN(v) <= STRLEN(e)` or `e` is not terminated by
0X the program halts; (5) if Tv is an open CHAR array and e is a string
... if `LEN(v) <= LEN(e)` the program halts." Its "Assignment compatible"
keeps both rules: rule 9 is "Te is an open array and Tv is an array of
equal base type" (voc's), and rule 11 is "Tv is an array of CHAR, Te is a
Latin-1 string or character array, and STRLEN(e) < LEN(v)". For `CHAR`
arrays, §9.2(4) decides which one applies.

**Oberon-07** (rule 4, "An open array may be assigned to an array of
equal base type") states no length rule and no terminator. Implementers
read it both ways, as section 3 shows.

## 3. What the implementations do

Each was probed on atla (2026-12-13), or read in its source, or both. The
probe programs are:

- **T1**: `buf: ARRAY 8 OF CHAR` holding "ab", assigned to `small: ARRAY
  4 OF CHAR`. The source is fixed, longer than the target, and holds a
  short string.
- **T2**: the same through a value `ARRAY OF CHAR` parameter `s`, with
  `small := s`.
- **T3**: "ab" in a 6-character open source, assigned to a 6-character
  target that held "xxxxx". Which bytes after the 0X are copied?
- **T4**: an unterminated 4-character open source, assigned to a
  4-character target.
- **T5**: `t := "abc"`, with `t` a `VAR ARRAY OF CHAR`.

| | T1 | T2 | T3 (bytes) | T4 | T5 |
|---|---|---|---|---|---|
| voc 5.4.3 | err 113 | trap (Halt -2) | 97 98 0 122 122 0 | copied, unterminated | err 113 |
| poc 0.20.0 | error | trap 9 | 97 98 0 122 122 0 | copied, unterminated | error |
| obc 3.3 | error | error | error | error | `abc` |
| oo2c 2.2.2 | error | error | error | error | error |

**voc 5.4.3 and poc 0.20.0** behave the same way (A21). T3 shows that the
whole source is copied, including the "zz" after its 0X. T4 leaves the
target with no 0X.

**obc 3.3** allows only the same type ("type ARRAY 4 OF CHAR is needed on
the RHS"), so not even an open source. It does allow a **string constant
into an open target** (T5). A string longer than that target traps at
run time: "string copy overflows destination ... In procedure COPY". obc
compiles `t := "..."` as `COPY`, but with a trap instead of truncation.

**oo2c 2.2.2** refuses all five ("Expression not compatible with variable
type `ARRAY'"), T5 included.

**BlackBox** (`bbcp` `4e568347`, `Dev/Mod/CPB.odc`, `CheckAssign`; read).
For an array target, the checker accepts a source whose form is
`Char8`, `Char16`, `String8` or `String16`: a character constant, a
string constant, `a$`, or a `+` result. It checks the source with
`CheckString` and rejects a constant that does not fit (err 114). A
source that is another array is accepted only if the target is fixed and
`EqualType(x, y)` holds; otherwise it is err 113. An open target therefore
takes strings, and nothing else. The x86 back end
(`CPV486.odc` `StringCopy`, `CPL486.odc` `GenStringMove`) copies a
character at a time, 0X included, and stops at the 0X. The count is the
target's length, so a target filled before any 0X arrives raises
`copyTrap`. Each operand of a `+` chain is appended into the target by
the same loop (`AddCopy`). That loop is the C5 in-place evaluation, and
`s := s$` is just its one-operand case.

**OfrontPlus** (`c78c5f85`, `Mod/OfrontOPB.cp`, `CheckAssign`; read, not
probed). In Component Pascal mode it is BlackBox's code. In its Oberon-07
mode (`OPM.Lang = "7"`) an open `CHAR` (or `SHORTCHAR`) array source
assigned to a fixed `CHAR` array is passed through `StrDeref`, the
implicit `$`. That reads Oberon-07 rule 4 as the terminator rule. An open
source of any other element type is err 113. A fixed source of another
length is accepted only if it is a string-constant array. An open target
is always err 113.

**OBNC 0.16.1** (Oberon-07; `src/Generate.c`,
`GenerateArrayAssignment`, and `lib/obnc/OBNC.h`, `OBNC_AAT`; read).
OBNC reads rule 4 the other way, as voc does. When either side is open,
it checks the source's length against the target's (an "array assignment
exception" if the source is longer), and then `memcpy`s the whole source.
It allows an **open target** under the same length check.

**A2 / Active Oberon** (A21's survey): a string constant into an open
`ARRAY OF CHAR` (rule 7), compiled through `CopyString`, which truncates.

## 4. What the survey shows

1. **Three ways to choose the terminator rule.** Component Pascal makes
   the program ask for it with `$`. Oberon+ and OfrontPlus's Oberon-07
   mode apply it to every `CHAR` array. voc, OBNC and poc never apply it
   and copy by length. Only the first changes nothing for a program
   written to the others.
2. **The two rules disagree on programs poc accepts today.** T3's
   "122 122" become "120 120" under the terminator rule: the target's
   own bytes after the 0X are kept. T4 becomes a trap under Component
   Pascal and Oberon+. Only T2 goes from a trap to working. A program
   that relies on the tail is unusual, but the change would happen
   silently. A21 adopted voc's rule because it changes nothing for
   programs that voc compiles.
3. **A string into an open target** is the one form every dialect that
   allows it agrees on: Component Pascal, Oberon+ (5), Active Oberon 7,
   and obc. They agree only on accepting it. Active Oberon truncates;
   obc, Component Pascal and Oberon+ trap. C4 has already chosen the
   trap for `+`.
4. **No 0X**: Component Pascal and Oberon+ trap, and `COPY` reads to the
   end. C2 has already chosen to read to the end for `+`, and S4 to
   apply C4 to a string source.
5. **Candidate 8 already contains the terminator rule.** Under C2 and C3
   (b), `v := s + ""` reads `s` to its 0X, copies that and a 0X into
   `v`, leaves the rest of `v` as it was, and traps 9 if it does not
   fit. That is §9.1(3) of Component Pascal. A `$` (or its equivalent in
   poc) would be the one-operand case of the same code.
6. **`COPY` already is the terminator rule, unchecked.** `COPY(x, v)`
   (`Oberon2.pdf` §10.3) copies `x` up to its 0X and writes a 0X. It
   leaves `v`'s bytes after that 0X as they were, and it reads an
   unterminated `x` to its end (T3's rule). It takes any `CHAR` array as
   source and target, so an open `VAR ARRAY OF CHAR` target too. It
   differs in two ways:
   - **Too long:** `COPY` silently truncates to `LEN(v) - 1`
     characters. Component Pascal, Oberon+, C4 and T4 trap instead.
   - **Form:** `COPY` is a statement. Component Pascal's `a$` is an
     expression, so it can also be a value or `x-` actual, a comparison
     operand, or a `+` operand. Only the last adds anything: comparisons already read to
     the 0X, and an actual can be the array itself.

   So for assignment the terminator rule is a **checked `COPY` written
   with `:=`**. That is why Oberon+ calls `COPY` "deprecated": its `:=`
   does the same job but halts instead of truncating. What candidate 3
   would add to poc is: (1) a trap in place of silent truncation, the
   main gain; (2) `:=` syntax, including a string constant straight into
   an open array (`t := "abc"` rather than `COPY("abc", t)`); and (3)
   an expression for a character array's string, which Component Pascal
   spells `a$` (not usable in poc; section 5).

## 5. What poc does today (probed, 0.20.0)

- T1 to T5 as in the table: A21's rule, from `Types.ArrayAssignable`
  (`src/front/Types.Mod:1217`). The LLVM back end has `CopyArrayBlock`
  (`LLVMCodeGenerator.Mod:3960`); the VAX one has the CMPL, the trap 9,
  and `MoveCounted`.
- **`$` is an identifier character** (A25, "Underscores and dollar signs
  in identifiers"): anywhere a letter may be, so `buf$` is one
  identifier, and a legal VMS one: poc targets VMS, where a name ending
  in `$` is valid, so **Component Pascal's `a$` cannot be poc's
  spelling** (the user, 2026-12-13). Today no code in `src/`, `rtl/` or
  `tools/` has an identifier that ends in `$`; that does not matter,
  since a VMS program may. `PLAN.md` candidate 8 ruled `a$` out as
  its concatenation symbol for the same reason.
- `COPY` already scans for the 0X on both back ends: `GenerateCopy`
  (`LLVMCodeGenerator.Mod:5192`), and `Copy`/`CopyOpen` in
  `VaxCodeGenerator.Mod` (around line 4373). poc's string comparison
  reads a character array to its 0X, or to its end if it has none.
- An open array is never a target, a string constant included
  (`semantic-reject-open-array-assign`).

## 6. Proposal

For the user to decide; numbered for reference.

**T1. Keep A21's rule for a bare character array.** `small := buf`
stays as it is: a compile-time error from a longer fixed source, a trap 9
from a longer open one, and the whole source copied. Reasons:

- It changes nothing for programs already written (point 4.2).
- Component Pascal, the dialect the terminator rule comes from, does not
  apply it to bare arrays either.
- It leaves the operator to say which copy is meant. That keeps poc
  apart from Oberon+, OfrontPlus-07 and OBNC, which read the same
  assignment in opposite ways.

**T2. Add an explicit string of a character array**: what Component
Pascal writes `a$`. It applies to any `CHAR` array: fixed, open, a slice
(S2), or a field or element. **Not as `a$`**: that is a legal VMS
identifier (section 5). Instead, a **predeclared function**, such as
`STR(a)`. A predeclared name can be redeclared, so it breaks no program
that already uses the name. It is poc's own spelling, and longer than a
selector.

**T2'. The smaller alternative: no new expression at all.** Adopt T4
for string constants and `+` results only, and drop T2 and T3. A checked
copy of a bare array is then spelled `v := s + ""` (C2 and C4 as
adopted), and `COPY` stays the truncating copy (point 4.6). This needs
no new name and no new node beyond what candidate 8 has, but `s + ""`
reads as a trick rather than as a copy. T2's function can be added
later without breaking anything. If chosen, T3 falls away, and T4, T6
and T7 apply to string constants and `+` results.

I recommend T2': it is the smaller step, and T2 stays open.

**T3. What the string is** (with T2). `STR(a)` reads `a` to its first
0X, or to its **end** if it has none. That is C2's rule and `COPY`'s, not
Component Pascal's trap. The result is a **string, as a `+` result is**
(C2): it may appear wherever C3 places a `+` result, namely an
assignment source, a value or `x-` `ARRAY OF CHAR` actual, a comparison
operand, a `COPY` source, and a `+` operand. It may not be a `VAR`
actual, a `++` operand, or a variable. `LEN` of it is an error at first,
as for `+`. It is not allowed on a constant, which is already a string.

**T4. Assigning a string to a character array**, where the string is a
constant, a `+` result, or (with T2) `STR(a)`: copy its `m` characters
and a 0X, leave the rest of the target as it was, and **trap 9 if `m >= LEN(v)`**. That
is C4's rule; a constant that is too long for a fixed target stays a
compile-time error. **The target may be fixed, open, or a slice** (S4
already says this for slices). That covers question 3 for strings:
Active Oberon's rule 7 and Oberon+ (5), with a trap instead of A2's
truncation, as in obc.

**T5. No open target for an array source.** OBNC's open target under a
length check is not part of candidate 3. It could be added later on
A21's terms without breaking anything, and S4 already handles slices,
the case where it matters most.

**T6. Build it with candidate 8, tier (b).** Front end: (with T2) a string-of-array
node, and a rule beside `ArrayAssignable` that lets a string reach an
open target. Back end: this is C2's operand read with one operand, an
appending copy with C4's trap. The LLVM back end scans for the 0X (as
`GenerateCopy` does), compares, and then `memmove`s. The VAX back end
uses `LOCC` and `MOVC3` in pieces of at most 65,535 bytes, the same code
`COPY` and `+` need. Overlap (`s := STR(s)`, `s := s + ""`) follows C5.

**T7. `-strict` rejects it.** The `.sym` file needs no change, because
the string is never a constant.

## 7. Sources

- `Component-Pascal-Report.pdf` §6.6, §8.1 (`$`), §8.2.4, §9.1, App. A
  ("Assignment compatible", "Array compatible").
- Oberon+ specification, local copy
  `OberonPlus/specification/The_Programming_Language_Oberon+.adoc`, §9.2
  (line 779 on) and "Definition of terms" (line 1687 on).
- `Oberon07.Report.pdf` §9.1, rule 4.
- BlackBox `bbcp` `4e568347`: `Dev/Mod/CPB.odc` (`CheckAssign`,
  `AssignString`), `CPV486.odc` (`StringCopy`, `AddCopy`), and
  `CPL486.odc` (`GenStringMove`, `copyTrap`), read through `strings`.
- OfrontPlus `c78c5f85`: `Mod/OfrontOPB.cp` (`CheckAssign`,
  `StrDeref`).
- OBNC 0.16.1: `src/Generate.c` (`GenerateArrayAssignment`) and
  `lib/obnc/OBNC.h` (`OBNC_AAT`, `OBNC_COPY_ARRAY`).
- `array-assignment-survey.md` (A21) for Oberon 1990, Oberon-2, Active
  Oberon, A2's `CopyString`, Oakwood, and voc's `CheckAssign`.
- Probes T1-T5, and T5 with a 7-character string into a 4-character
  target on obc, run on atla 2026-12-13 with voc 5.4.3, obc 3.3, oo2c
  2.2.2 and poc 0.20.0 (`e7fd1f17`).
