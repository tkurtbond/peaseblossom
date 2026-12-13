# Array slices: what other languages do (Phase 19, candidate 1)

Written 2026-12-13 for Phase 19 candidate 1 (`PLAN.md`, "Slices of
one-dimensional arrays", from `000-todo.org`), which had no design yet.
This note says what each source *does*, from its definition, its source
or a probe, then what poc does today, and ends with a proposal for each
question. It reads the candidate beside candidate 8, concatenation,
adopted the same day (`concatenation-survey.md`, C1-C7), and candidate 3,
the terminator-based `ARRAY OF CHAR` assignment rule. Nothing here
changes poc.

## 1. The questions

1. Is there a slice at all, spelled how: an index range (`a[i..j]`,
   `a[i:j]`), or a predeclared procedure (`SUBARRAY`, `Slice`)? Are the
   bounds inclusive, or a start and a count?
2. Is a slice a *view* of the array (a designator, no copy) or a copy?
3. Where may it appear: an actual parameter only, the source of an
   assignment, an assignment target?
4. What does an assignment to or from a slice require of the lengths:
   equal, no longer, or anything (truncation)?
5. Overlap: `a[1..5] := a[0..4]`.
6. Bounds: what is checked, is an empty slice allowed, and how is one
   written?
7. Which dimension: the first only, any one, several at once, with a
   step?
8. Is the slice's first index 0, or the first index of the range?

## 2. What the language definitions say

| Source (local file) | Says |
|---|---|
| Oberon-2 (`Oberon2.pdf`), Oberon-07 (`Oberon-2012/Oberon07.Report.pdf`, rev. 2016), the revised Oberon-2 of 2020, Oakwood | **No slices.** A selector is `"." ident \| "[" ExpList "]" \| "^" \| "(" qualident ")"`; `..` appears only in set elements and `CASE` labels. A *row* of a multi-dimensional array (`m[i]`) is the only sub-array, and it can be passed to an open-array formal. |
| Component Pascal (`Component-Pascal-Report.pdf`) | **No slices**: the designator adds only `$` (the string in a character array) to Oberon-2's. |
| Oberon+ (`oberon-lang/specification`, local clone `66b31f3`) | **No slices**: the selector is Oberon-2's (its grammar, lines 604 and 1783 of the `.adoc`). |
| Active Oberon / ETH Oberon 2019 (`Active-OberonLanguageReport.pdf`) §10.2, App. A.6 | **Ranges, on math arrays only.** `RangeExpression = SimpleExpression \| [SimpleExpression] ".." [SimpleExpression] ["BY" SimpleExpression] \| "*"`, so open ends, a step and "all of this dimension". Indexing a math array (`ARRAY [*,*] OF REAL`) with ranges gives "a designator denoting a (rectangular, regular) part of the array": a **view**, in **any dimensions at once**, **inclusive** (`a[1..3,2..4] := c` with `c` 3 by 3). Assignment to one needs the same shape ("shape must match", checked at run time when dynamic: "dynamic dimension check"); assignment *from* one to a math-array variable allocates when needed. Ordinary arrays (`ARRAY n OF T`, `ARRAY OF T`) take no range: Fox's `AppendIndex` accepts only an integer there ("invalid index"; `FoxSemanticChecker.Mod`, `oberon-a2`), and a range over a pointer to an array is refused ("forbidden range valued indexer over pointer to array"). |
| Modula-3 (`m3-defn-complete.pdf`) §2.6.3, §2.3.1, §2.2.3 | **`SUBARRAY(a, from, for)`**, a predeclared function: "It does not copy the array; it is a **designator if a is, and is writable if a is**." Its type is `ARRAY OF ElemType(a)`, an open array; "If a is a multi-dimensional array, SUBARRAY applies only to the top-level array"; it starts at 0 whatever `a`'s index type ("if from is zero, the subarray is a prefix of a"); "a checked runtime error if from+for exceeds NUMBER(a)". A start and a **count**, so `SUBARRAY(a, i, 0)` is empty. Arrays "are assignable if they have the same element type and **shape**", with a run-time check when either is open; and "if v and e are **overlapping subarrays**, the assignment is performed in such a way that no element is used as a target before it is used as a source" (§2.3.1). |
| ISO Modula-2 (gm2's EBNF, `gm2-16.2.0.pdf`), PIM Modula-2 | **No slices**: `SubDesignator := "." Ident \| "[" ExpList "]" \| "^"`. gm2's `DynamicStrings.Slice(s, low, high)` is a library function that copies into a new heap string. |
| Ada (ARM 4.1.2, 5.2) | **`A (L .. H)`**, inclusive, on any one-dimensional array: a **view**, a variable if `A` is, so an actual for an `in out` parameter and an **assignment target**. It **keeps `A`'s indices** (`A (2 .. 4)'First = 2`). `L > H` is a null slice. Assignment needs **equal lengths** (`Constraint_Error` otherwise) and is defined as if the source were copied first, so overlap is safe. |
| Go (the specification, "Slice expressions") | **`a[lo:hi]`**, half-open, on an array, a slice or a string; on an array it makes a *slice value* (pointer, length, capacity) that refers to it: a **view** that can be stored, returned and outlive the statement. Indices from 0; `a[lo:hi:max]` limits the capacity. `copy` handles overlap; `append` into a slice that has spare capacity writes the array beneath it. |

## 3. What the implementations do

Probed on atla (2026-12-13), or read in their source.

**voc 5.4.3, obc 3.3, oo2c 2.2.2** (probed): `Sum(a[2..4])` is a syntax
error in all three ("']' missing", "unmatched subscript bracket at token
'..'", "Expected symbol `]'"). **OfrontPlus** (source, `OfrontOPP.cp`)
reads `..` only in set elements and `CASE` labels.

**Free Pascal 3.2.3** (probed). `a[2..4]` is allowed **only as the
actual for an open-array parameter** (and `slice(a, n)`, the first `n`
elements, likewise). Inclusive; the callee sees indices from 0
(`High(x) = 2`); a **view**: a `var` formal changes the caller's array
(`Bump(a[2..4])` left `0 1 102 103 104 5 ...`). `a[i..i-1]` with `i` a
variable is an empty array (`Length` 0); `a[5..4]` with constants is a
compile-time error ("High range limit < low range limit"). **Bounds are
not checked**, even with `-Cr`: `a[3..i]` with `i = 12` on an `array[0..9]`
read two words past the end and printed them. `b := a[2..4]` and
`a[2..4] := b` are refused ("Incompatible types", "Illegal expression").

**GNAT 16** (probed). Everything ARM 4.1.2 says: a slice passed `in out`
changed `A`; `A (2 .. 4) := B` copied three elements; `A (1 .. 5) := A
(0 .. 4)` shifted correctly (`0 0 1 7 8 9 ...`, no element smeared);
`A (5 .. 4)` is empty with `'First = 5`; a wrong-length assignment and a
bound past the end both raise `Constraint_Error` (the first also a
compile-time warning when the lengths are static); `S (1 .. 5) & S (8 ..
12)` concatenates slices of a `String`.

**Go 1.26** (probed). `a[2:5]` has length 3 and capacity 8 and refers
to `a`; `bump(a[2:5])` changed `a`; `copy(a[1:6], a[0:5])` shifted
correctly; `a[5:5]` is empty; `a[3:k]` with `k = 12` panics ("slice
bounds out of range [:12] with length 10"). `append(a[2:4], 999)`
**overwrote `a[4]`**, because the slice had spare capacity: the cost of
a view that can be stored and grown.

## 4. What the survey shows

1. **No Oberon has slices of ordinary arrays.** Active Oberon's ranges
   are part of its math arrays, with their own types and descriptors;
   on `ARRAY n OF T` Fox refuses them. Modula-3's `SUBARRAY` and Ada's
   slices are the precedents in the family's neighbourhood, Free
   Pascal's open-array actuals the nearest in size to what poc could do.
2. **Every one is a view, none a copy.** Modula-3 says so in as many
   words; Ada, Free Pascal and Go show it in a probe. A copying slice
   would need a temporary and give nothing an assignment from the view
   does not.
3. **The view is an open array.** Modula-3 types it `ARRAY OF T`, Free
   Pascal passes it to an open-array formal, and both index it from 0.
   Ada keeps the base's indices, which Oberon's 0-based arrays have no
   use for.
4. **Writable if the base is.** Modula-3's rule, and Ada's. Free Pascal
   writes through a `var` formal too.
5. **Assignment needs equal lengths** where slices are targets at all:
   Modula-3 (shape), Ada (`Constraint_Error`), Active Oberon (shape). No
   one truncates, and no one leaves a tail untouched as A21 does for a
   fixed target and a shorter source.
6. **Overlap is defined**, as if through a copy: Modula-3 says so, Ada
   and Go's `copy` do it. Once slices exist, overlap is the ordinary
   case (`a[1..n] := a[0..n-1]` is a shift).
7. **Inclusive `..` is the Oberon spelling.** Active Oberon's ranges and
   Ada's slices use it, and it is already Oberon's range in set elements
   and `CASE` labels. Its awkward case is the empty slice, which Ada
   writes `L .. L-1`; Free Pascal refuses it with constant bounds.
   Modula-3's start-and-count and Go's half-open spelling have no such
   case, but neither looks like anything else in Oberon.
8. **Bounds are checked** everywhere but Free Pascal.
9. **The first dimension only**, except Active Oberon, whose math arrays
   carry strides. Modula-3 applies `SUBARRAY` to "the top-level array".
10. **A slice that can be stored outlives what it views** (Go): Go
    needs its collector to keep the array alive and has the `append`
    surprise. A slice that exists only inside an expression or an
    actual, as in Free Pascal and Modula-3, has neither problem.

## 5. poc today

- **Syntax**: `a[2..4]` is "expected ']'" (probed, poc 0.20.0). `..` is a
  token already, and the lexer reads `48..57` as two integers in `CASE`
  labels and array literals, so `a[2..4]` lexes today.
- **Open arrays** (`language-extensions.md`, "Open arrays"): an
  open-array actual is the address of its first element and one hidden
  word per open dimension, its length, on LLVM and the VAX alike; a
  `["C"]` formal gets the bare address and a `["VMS"]` open `ARRAY OF
  CHAR` a `CLASS_S` descriptor (address and length). A slice is exactly
  such an address and length, and **a row of a larger array** (`m[i]`)
  is passed this way already.
- **The collector** scans the stack conservatively and keeps a block
  alive for a word that points "anywhere into" it, interior pointers
  included (`GarbageCollectedHeap.Mod`, both `rtl/llvm` and `rtl/vax`).
  A slice of `p^` held only in a callee's parameter keeps `p^` alive.
- **No empty open array exists today.** `NEW(p, 0)` traps 7, a constant
  length must be positive, and `LEN("")` is 1. A slice `a[i..i-1]`
  would make the first zero-length open array: value-parameter copies,
  `COPY`, string comparison and C callees have never seen one.
- **Overlapping copies.** LLVM lowers every array copy to
  `llvm.memmove`, so overlap is already safe there. The VAX copies an
  open-array assignment's bytes with `MoveCounted`, `MOVC3` in **forward
  pieces of at most 65,535 bytes**; `MOVC3` itself handles overlap within
  a piece, but forward pieces do not when the destination starts after
  the source and the overlap spans more than one piece. Today no two
  distinct arrays overlap, so nothing goes wrong; with slices,
  `a[1..n] := a[0..n-1]` on an array over 64 KiB would. `SYSTEM.MOVE`
  calls `POC_MOVE`, which moves as `memmove`, so the fix is at hand.
- **A21** (array assignment): a fixed target takes a fixed source no
  longer than it, or an open one, which traps 9 when too long; an open
  array is never a target.

## 6. Proposal

Adopted whole by the user 2026-12-13 (`PLAN.md`, Phase 19 candidate 1); numbered for reference.

**S1. Syntax: `a[lo..hi]`, inclusive**, Active Oberon's and Ada's
spelling and Oberon's own `..`. Open ends: `a[lo..]` to `LEN(a) - 1`,
`a[..hi]` from 0. No `BY` step and no `*`. A range may be only the
**last** element of an index list: `m[i, 2..4]` is `m[i][2..4]`, while
`m[2..4, i]` is an error, since a reader who knows Active Oberon would
take it for a column.

**S2. A view, typed as an open array.** `a[lo..hi]` is a designator of
type `ARRAY OF T` (`T` the element type, inner dimensions kept), its
indices from 0 and its length `hi - lo + 1`; **writable if `a` is**
(Modula-3's rule), so a slice of an `x-` parameter, a string constant or
a read-only import is read-only. No slice variables: a slice exists only
where it is written, so it cannot outlive its array. `LEN` of a slice
whose bounds are constants is a constant.

**S3. Where it may appear: wherever an open-array designator may**, and
as an assignment target:

- an actual for an open formal: value, `VAR` (if writable), `x-`,
  `["C"]` (the bare address of `a[lo]`), `["VMS"]` (a descriptor);
- `LEN`, indexing, the source of an assignment under A21 unchanged
  (trap 9 from a slice longer than its fixed target), `COPY`'s source,
  and `COPY`'s destination (truncating into that segment, 0X-terminated,
  as `COPY` does);
- an operand of `+` (C2: read to its first 0X, or its end) and of `++`
  (C6), and the target of either.

**S4. A slice as an assignment target: equal lengths.** Modula-3, Ada
and Active Oberon all require it, and nothing in the survey truncates or
leaves a tail. A source of another length traps 9, and when both lengths
are constant it is a compile-time error. A **string** source (a string
constant or a `+` result) follows C4 instead, as for any character
array: it must fit with its 0X (trap 9 otherwise), and the rest of the
slice is untouched. That keeps `s[0..k] := "ab"` meaning what `s := "ab"`
means.

**S5. Overlap: as if through a copy**, Modula-3's rule. LLVM's
`memmove` does it already; the VAX's `MoveCounted` moves its pieces
**backward** when the destination starts after the source (or calls
`POC_MOVE`). Two slices of one array passed as `VAR` actuals alias, as
passing one array twice does today: allowed, the program's concern.

**S6. Bounds: `0 <= lo`, `hi < LEN(a)` and `lo <= hi + 1`, always
checked**, trap 2 as an index. **An empty slice is allowed**
(`lo = hi + 1`): `s[0..k-1]` with `k = 0` is the ordinary case of a
prefix, and C2's `s[0..k-1] + t + s[k..]` (an insertion) needs it at
both ends. Constant bounds with `hi < lo - 1` are a compile-time error.
The zero-length open array this makes is new to poc, so every place that
takes an open array gets a fixture with one.

**S7. The first dimension of the indexed array only.** `m[2..4]` is an
`ARRAY OF ARRAY n OF T`; `m[i][2..4]` slices a row. A column, or any
inner-dimension slice or step, needs a stride in the dope vector and so
a change to every open-array parameter: not proposed. `p[lo..hi]` on a
pointer to an array dereferences, as `p[i]` does.

**S8. A slice of a string constant** is a read-only `ARRAY OF CHAR` view
of its characters, by S2, not a string constant: `"hello"[1..3]` has
length 3 and no 0X. It does not fold, at first.

**S9. `-strict`** rejects a slice, and the `.sym` file needs no change:
a slice is never a type, a constant or a declaration.

**What it meets.** Candidate 8 (C1-C7): S3 makes slices `+` and `++`
operands and targets, and S5 is the address-range test C5 needs, which
slices make the common case (`s := s[0..k-1] + t + s[k..]`). Candidate
3: whatever it decides about a character array's 0X applies to a slice
as to any open array. Candidate 6 (run-time-length arrays): independent;
a slice needs no storage of its own.

**Cost.** The parser (a range as the last index), the checker (the open
type, writability, constant `LEN`, the static checks), and on each back
end an address, a length and three comparisons: a few days in all. Slice
targets and the VAX's backward pieces add a day or two; the fixtures
for empty open arrays, a day.

## 7. Sources

Local: `Oberon2.pdf` and its extracts; `Oberon-2012/Oberon07.Report.pdf`;
`Oberon-2-2020/The-Revised-Oberon2-Programming-Language.pdf`;
`oakwood-guidelines.pdf`; `Component-Pascal-Report.pdf`;
`Active-OberonLanguageReport.pdf` (2019); `Modula-3/m3-defn-complete.pdf`;
`Modula-2/gm2-16.2.0.pdf`, all under `~/Reference/Computer/Languages/`.
Source clones under `/usr/local/sw/src/lang/Oberon/`: `oberon-a2`
(`source/FoxSemanticChecker.Mod`), `OberonPlus/specification`
(`66b31f3`), `OfrontPlus` (`Mod/OfrontOPP.cp`). Ada's ARM 4.1.2 and 5.2
and Go's specification from memory, each checked by a probe. Probes on
atla with voc 5.4.3, obc 3.3, oo2c 2.2.2, fpc 3.2.3, GNAT 16, Go 1.26 and
poc 0.20.0. poc's own: `doc/developer/language-extensions.md`, "Open
arrays"; `src/back/llvm/LLVMCodeGenerator.Mod` (`llvm.memmove`);
`src/back/vax/VaxCodeGenerator.Mod` (`MoveCounted`, `CopyBytes`, `Move`).
