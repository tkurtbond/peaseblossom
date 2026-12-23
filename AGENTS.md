# Peaseblossom

Peaseblossom is a from-scratch Oberon-2 compiler. The compiler executable is
named **`poc`** (Peaseblossom Oberon Compiler).

## Target backends

Two desired outcomes, i.e. two backends sharing a common front end:

1. An **LLVM-based** backend, for 32-bit and 64-bit machines. Beyond
   Linux, this backend must also run on **NetBSD, OpenBSD, and FreeBSD**
   — a portability goal, not just a word-size one, so the runtime's
   OS-facing layer (I/O, process/argv setup) needs to be written with all
   four Unix-likes in mind rather than assuming Linux-only libc/syscall
   behavior.
2. A **bespoke backend** targeting **VAX/VMS 5.5-2** — a specific, dated
   VMS release on the VAX architecture (pre-dating OpenVMS/Alpha). LLVM
   does not target VAX, so this backend cannot reuse the LLVM path and
   needs its own code generator.

This implies the front end (lexer, parser, AST, semantic analysis/type
checking) should be kept backend-agnostic from the start, with codegen
factored out behind a clean interface, since the two backends have nothing
in common at the instruction-selection level.

## Language specification

**`Oberon2.pdf` is the authoritative spec for Peaseblossom**: the later
revision of the Oberon-2 report by H. Mössenböck and N. Wirth (exported to
PDF in 2007; a 2022 save changed no text), kept under
`~/Reference/Computer/Languages/Oberon/` with `pdftotext` extracts
`Oberon2-{layout,no-layout}.text`. The original ETH report of October 1993
(`Oberon2-Report.pdf`) and Appendix A of Mössenböck's *Object-Oriented
Programming in Oberon-2* (`oop_in_oberon-2_book.pdf`, an intermediate
state) are background only, for history or an explicit comparison. Where
in doubt about a rule, `Oberon2.pdf`'s wording controls.
`doc/developer/oberon-2-reports.md` describes the four texts and lists where
`Oberon2.pdf` differs from 1993, all in one direction: pointers start NIL
(§6.4), forward declarations need "identical" parameter lists (§10),
`Trees.Init` becomes `NewTree`, an `ARRAY OF CHAR` parameter matching a
string must be a value parameter (Appendix A), `ASSERT` is gone (only
`HALT(x)`), and the FOR statement evaluates its start value first and
types its bounds by compatibility (§9.8).

## Reference implementation: Vishap Oberon (voc)

Vishap Oberon is the reference implementation for cross-checking semantics
and running comparison programs, and it is the Stage 0 compiler that
bootstraps poc.

- Binary: `/usr/local/sw/versions/voc/git/bin/voc` (and `showdef`).
  Libraries: `/usr/local/sw/versions/voc/git/lib`. Headers and symbol files:
  `.../2/{include,sym}` (`-O2` size model) and `.../C/{include,sym}` (`-OC`).
- Read-only source clone (`github.com/vishapoberon/compiler.git`):
  `/usr/local/sw/src/lang/Oberon/vishap/compiler`. The compiler passes are
  `src/compiler/OP{B,C,M,P,S,T,V}.Mod`. The bundled libraries are under
  `src/library/{misc,ooc,ooc2,oocX11,pow,s3,ulm,v4}`. Documentation is in
  `doc/*.md` (`Features.md` lists voc's extensions).
- Version: "Oberon-2 compiler v5.4.3 [2026/12/08] for gcc LP64 on fedora",
  based on Ofront (J. Templ). Until 2026-12-08 it was v2.1.0 (`552eade0`),
  with which every bug in vishap-bugs was found; the move is recorded in
  `doc/developer/bootstrapping-with-voc.md`, "The voc version".
- **Both paths are the same on every development and test machine**: atla
  (Linux, the development host), the local VMs `cymoril` (OpenBSD i386),
  `artos` (NetBSD amd64), `alerik` (FreeBSD amd64) and `rackhir` (FreeBSD
  arm64), and the office machines `erekose` (OpenBSD i386) and `terhali`
  (NetBSD amd64). **Which run when** (user, 2026-09-26): a change is
  checked (`make check` on atla, `gmake check-stage1` on the VMs) on atla,
  cymoril, artos and alerik before it is committed. rackhir (emulated, slow, the only
  non-x86) runs separately on pushed commits, after changes where the
  architecture matters (calls, arithmetic, memory layout, the runtime's C
  calls, the collector) and at each phase's close-out; what it finds is
  fixed in a later commit. voc's programs need `<voc>/lib` on
  `LD_LIBRARY_PATH` except on Linux, and `ssh host cmd` gets neither that
  nor voc on `PATH`, so `test/testenv.sh` sets both (`VOC_BIN_DIR`,
  `VOC_LIB_DIR`).
- **The VAX/VMS development system** (Phase 15 on; the user, 2026-10-05): a
  SIMH `microvax3900` on atla running VMS 5.5-2H4 with UCX, at
  `192.168.2.20` while SIMH runs. The unprivileged users `poc` and `poc2`
  (homes `DUA1:[USERS.POC]` and `[USERS.POC2]`, both UIC group 128; `poc2`
  since 2026-10-16) have telnet and FTP. The tools (`vax-do`, `vax-run`,
  `vax-assemble`) take whichever account's lock is free, so two runs go at
  once; `VAX_USER=poc` pins one (`tools/vax-lock.sh`; `vax-stages` pins
  `poc`, whose `[.BIN]` gets `POC.EXE`). Every connection waits
  `VAX_LOGIN_GAP` seconds (default 2) after the last (`tools/vax-pace`):
  UCX 3.1 crashes under a fast stream of logins (2026-10-12, -13, 12-11). **Their passwords are in the
  user's `~/.netrc-poc-vax` (mode 600; not `~/.netrc`, which the user's
  other VAX needs, since 2026-10-08), never in the repo or a command line,
  and are never to be printed**: `curl --netrc-file ~/.netrc-poc-vax -P -
  ftp://192.168.2.20/` lists the home directory. FTP works only in **active mode** (curl's `-P -`; in `ftp`,
  turn passive off first), and text must go in **ASCII mode** (curl's
  `--use-ascii`), or VMS stores it as fixed 512-byte records. The user's
  tmux windows are numbered differently each time a tmux is started
  (2026-10-15): ask the user for the current order before using one. One
  window runs SIMH itself, the VAX's operator console: never type into it
  unless the user asks. DCL commands may be typed (`tmux send-keys`; the
  user, 2026-10-05) only into a telnet session the user confirms is logged
  in as `POC`, and kept to `POC`'s own directory.
- CLI: `voc options {files {options}}`. Options before the first file apply
  to all files, options after a file apply only to that file, and repeating
  a flag toggles it.

**Size models.** Under `-O2` (the default) `SHORTINT`/`INTEGER`/`LONGINT`
are 8/16/32 bits. Under `-OC` (Component Pascal sizes) they are 16/32/64.
`SET` is 32 bits under both: `Features.md` says 64 for `-OC`, but `OPM.Mod`
says 4 bytes, and poc follows the source. poc models the same two for the
programs it compiles (`-O2`/`-OC` flags, default `-O2`; `MemoryLayout.Mod`).

**How poc itself is built.** `tools/bootstrap/stage0` builds poc with voc
`-OC`, and Stage 1/2 stay at `-OC`: poc needs an 8-byte `LONGINT`
(`Types.Value.intVal`, the constant folder, `DecimalToDouble`). poc's own
source stays strict `Oberon2.pdf` (`make check-strict`, part of `make
check`) and must also type-check under `-O2` (`make check-o2`, part of
`make check` too; `doc/history/project-history.md`, "poc's own source under
`-O2`"). Without voc, Stage 0 is built by
`BOOTSTRAP_POC` or from a release tarball's `seed/` (`doc/history/phases/phase-13.md`,
steps 4-5: `make seed`, `check-seed`, `dist`, `distcheck`).

**voc's extensions beyond the report** (mostly in `Features.md`). Assume none of them
for poc unless it adopted them:

- `HUGEINT`, `SYSTEM.ADDRESS`, `SYSTEM.INT8/16/32/64`, `SYSTEM.SET32/64`:
  adopted, with poc's own rules (see "Language extensions beyond
  Oberon2.pdf" below).
- Read-only parameters marked `-` (`PROCEDURE P(x-: T)`: passed by
  reference, not assignable; Oakwood 5.13, which recommends against it; not
  in `Features.md`, only in voc's `OPP.Mod`): adopted, taking any
  expression, as voc's does not (see "Read-only parameters" below).
- Pointers start NIL (`-p`, on by default), as `Oberon2.pdf` says too.
- Run-time checks: `-a` (assert), `-t` (type guard) and `-x` (index) are on
  by default, `-r` (range) is off.

**Which of voc's options poc has** (Phase 12 step 1, decided with the user
2026-09-27; `doc/developer/voc-options.md` has the table, option by option): `-r` is
`poc -range-checks`, `-M` is `-static`, `-V` is `-verbose -verbose` (the commands; one `-verbose` lists the source and `.sym` files read and written),
and `-link <arg>` stands for voc's `LDFLAGS`/`LDLIBS`. `-S` and `-m` are
`-emit-llvm-ir` and `-build`; `-c` is `-compile` (step 2f). poc's checks
cannot be turned off (`-a`, `-t`, `-x`, `-p`); `-e`/`-s`/`-F`, `-f`, `-OV` and
`-A..` do not apply.

## VAX/VMS documentation: the target is VMS 5.5-2

The VMS target is **VAX/VMS 5.5-2** (August 1992). Take facts about the
system - the linker, MACRO-32, the RTLs, system services, RMS, DCL, the
calling standard - only from manuals for that release or, where its set
does not carry the manual, the nearest earlier 5.x release, checked against
the 5.5 and 5.5-2 release notes. Manuals for later releases
(`OVMS_PROG_ENVIRON.PDF` is VAX 6.0/AXP 1.5, `OpenVMS_RMS_RTL_Library.pdf`
is 7.3, `HP OpenVMS Programming Concepts Volume II` is 2005, and everything
under `VSI/` and the `HPE_*` files) are context for a concept at most.
`~/Reference/Computer/OS/VMS/` holds what we have; a manual found later is
saved there under its original file name. `vax-vms-manuals-to-get.md` lists
which release each local file belongs to, what to fetch and why, and where
(bitsavers), and how to fetch it (a browser-like `User-Agent`); so far only
the calling standard (`AA-LA66B`) and the Linker manual with the object
language (`AA-LA62A`) are downloaded.

## Toolchain: LLVM (clang/llc)

`LLVMToolchainDriver.Mod` shells out to `clang` rather than linking LLVM's
C++ API: on atla Fedora's 22.1.8 (host triple `x86_64-redhat-linux-gnu`),
on the BSDs their plain `clang` (19 on OpenBSD and FreeBSD, 21 on NetBSD).
`doc/developer/llvm-toolchain.md` has the full account; what matters most:

- One `.ll` and one `-fPIC` object per module. Each defines
  `<M>.-key.<O2|OC>.<hash of its .sym>` and `<M>.-target.<triple>` and
  refers to its imports' keys, so an importer links only with the
  interface it was compiled against.
- Every emitted `.ll` sets its own `target datalayout` (`LLVMTypes.
  DataLayout`) and `target triple`; without them clang silently uses the
  host's. 32-bit x86 BSDs also get `override-stack-alignment` = 16 and
  `"stackrealign"` on `@main` (`LLVMTypes.NeedsStackRealignment`).
- 32-bit x86 Linux gets `-march=i686` on every clang command, since
  clang's default there (pentium4) uses SSE2; the BSDs keep their own
  defaults, none above i686 (`doc/developer/32-bit-x86-cpu.md`).
- Libraries (`src/driver/Libraries.Mod`): `poc -library`; the path is
  `-library-path`, `POC_LIBRARY_PATH`, `<poc's dir>/../lib/poc`. `make`
  builds `rtl/llvm` and `rtl/common` (pure Oberon, every target's) as
  `poc-rtl`; the bootstrap stages compile it from
  source. A library from another poc version is refused.
  `-no-shared-library` makes only the archive (`no-shared` in the
  manifest), which a library with a shared object cannot need, and which
  `-shared-libraries` links with a warning
  (`doc/developer/static-only-libraries.md`).
- `<M>.c` beside `<M>.Mod` is the module's part in C, compiled and linked
  with it (`rtl/llvm/Platform.c`).
- `src/driver/Version.Mod` holds the version, `tools/build-info` the
  commit. `make install`/`uninstall`; `make check-install`, `check-opt2`
  and `check-lto` are not part of `make check`.
- `make doc` writes the guides, poc(1) and `doc/developer/` as HTML and
  PDF in `build/doc` (pandoc from GFM, xelatex, `tools/doc/pdf.lua`;
  mandoc and groff for poc(1)); `make dist` puts them in the tarball, and
  `make install` installs only the guides' and poc(1)'s. A
  `<placeholder>` outside backquotes is lost as HTML, on GitHub too:
  write `\<placeholder\>`.
- `-opt` defaults to 2, but 0 for 32-bit x86 (x87 reals); `-O2`/`-OC` are
  size models, not optimization levels.
- `llc` is a debugging aid only (`llc <file>.ll -o <file>.s`).

### voc bugs that affect building poc

Bugs in voc (found in 2.1.0) that reach poc's own source or Stage 0, each with the
workaround poc uses, are in `doc/developer/bootstrapping-with-voc.md`. Check there
before puzzling over an error that looks bogus, and keep the workarounds:

- A procedure calling itself from inside its own `WITH` branch gets a false
  "incompatible assignment" error.
- An integral `LONGREAL` literal >= 2^31 (`1.0D10`) gets "Value out of range".
- A `REAL` literal with exponent 38, or a `LONGREAL` one with 308, gets
  "number too large".
- `LONG(SHORT(x))` is folded to `x`.
- `DIV`/`MOD` go wrong near `MIN(LONGINT)` under `-OC`.
- `Files` renames a file by a name relative to the directory current when
  it was opened, and `Files.Delete` fails on an open file.
- The collector misses a pointer held only in a callee-saved register
  (Stage 0 is linked with `tools/bootstrap/voc-heap-gc-spill.c`).

Every voc bug found so far, with reproducers and fixes, is in the separate
vishap-bugs repository (`~/Repos/Oberon/vishap-bugs`); a note in poc's
source or tests that voc does otherwise cites its issue number
("vishap-bugs 18").

## Language extensions beyond Oberon2.pdf

`doc/developer/language-extensions.md` holds the full text of every section below:
what a program compiled by poc can observe where poc goes beyond
`Oberon2.pdf`, or picks an answer where the report says nothing. Each
section there has the same heading as here, so a reference elsewhere to
`AGENTS.md`, "<section>" leads to the right place. Read the matching section
before you change what the checker accepts or how the backend behaves in
that area.

### HUGEINT (implemented)

An 8-byte signed integer, taken from voc. In the numeric hierarchy it sits
between `LONGINT` and `REAL`. Appendix A's rules go by rank, so they needed
no other change.

### SYSTEM subset (implemented)

`ADDRESS` is its own integer type, as wide as a pointer, not an alias of
`LONGINT`; it and any integer type of its width include each other. Also: `ADR`, `GET`, `PUT`, `VAL`, `MOVE`, `BYTE` (a parameter
takes a `CHAR`, a one-byte `SHORTINT`, a `BYTE`, a `VAR` one a `BOOLEAN`
too: Oakwood's rule and voc's, 2026-10-02), `PTR` (opaque:
no guard, `IS` or `WITH`), `LSH`/`ROT`, `BIT` (a bit string starting at `a`),
`SYSTEM.NEW` (untraced) and `INT8/16/32/64` (exact widths under both size
models). `CC`, `GETREG` and `PUTREG` are not implemented.

### `SYSTEM.SET32` and `SYSTEM.SET64` (implemented, Phase 11 step 6)

`SET` has 32 bits under both size models. `SET64` is a separate 8-byte set
that includes `SET`. A constant set gets the narrowest set type its value
fits.

### Pointers, `NEW` and the runtime (implemented, Phase 9 step 5)

Every dereference is checked for NIL (exit 4). A `NEW` that fails traps
(exit 11; on the VAX `LIB$STOP` of `LIB$_INSVIRMEM`) after calling the
out-of-memory hooks (`GarbageCollectedHeap.AddOutOfMemoryHook`, 16 at most:
a 17th is exit 21), never leaving NIL (2026-11-30); at the heap's ceiling
also after five collections in a row that each left under 2% free
(`SetFutileCollectionLimit`, 2026-12-01). After a collection the heap grows
to twice the live data (`SetGrowthFactor`, 125..1000 per cent, 2026-12-15). Five environment variables (VMS: logical names) `POC_HEAP_LIMIT`, `_CHUNK`, `_GROWTH`, `_FUTILE`, `_MARK_STACK` give these settings when a program starts, winning over its setter calls (item 29). `&` and `OR` short-circuit. `NEW` pulls in
`GarbageCollectedHeap`/`ModuleTable` from the import path. Every variable
starts at zero, locals included (Phase 11 D16, 2026-09-26).
`GarbageCollectedHeap.RegisterFinalizer` (Phase 12 step 5c, voc's `Heap`'s):
a finalizer runs after the collection that finds its object unreachable,
and for every object still registered when the program ends, traps
included (`atexit`).

### Type-bound procedures and `VAR` record parameters (implemented, Phase 9 step 6)

A call dispatches on the receiver's dynamic type. A `VAR` record parameter
carries its actual argument's type tag as a hidden argument (except in
`["C"]` procedures).

### Open arrays (implemented, Phase 9 step 7)

An open array's lengths travel as a dope vector of word-sized integers. A
value parameter is copied on entry. A pointer to an open array uses voc's
block layout. A `NEW` length that is not positive traps (exit 7). Any number
of open dimensions (at most 8 until 2026-09-25, Phase 11 A17).

### Procedure values, `ASH`, `MAX` and `MIN` (implemented, Phase 9 step 8)

A procedure name can be used as a value, except a predeclared, type-bound,
nested or external one. Calling a NIL procedure value traps (exit 4). `ASH`
has the wider of `LONGINT` and `x`'s type.

### Constant expressions (implemented, Phase 9 step 10)

A constant integer expression has the minimal type its value fits. Folding
is done in 64 bits and is an error only past `HUGEINT`. `ORD`, `ABS`, `CHR`,
`CAP`, `ENTIER`, `LONG`, `SHORT` and `ODD` fold. `ENTIER` out of `LONGINT`'s
range traps (exit 8). `LEN` of a fixed-length dimension is a constant of type
`LONGINT` but assignable wherever its value fits, and `NIL` is a constant
(2026-10-02, as voc).

### Overflow, division and reals (decided, Phase 11 C5)

Integer overflow wraps, and that is a promise. `DIV`/`MOD` floor. A zero
divisor raises `SIGFPE` on x86, and on ARM gives a value with no fault. Real
arithmetic is silent IEEE 754 (on 32-bit x86 only at `-opt 0`, its default:
x87). `ENTIER` is the one deliberate trap.

### Array assignment (decided and implemented, Phase 11 A21)

voc's rule is adopted: a fixed array can be assigned from a fixed array no
longer than it, or from an open array, with the same element type. An open
array is never an assignment target. An open source that is too long traps
(exit 9).

### FOR final value (decided and implemented, Phase 11 D10, 2026-09-25)

Stricter than `Oberon2.pdf` §9.8, as voc: `high` in `FOR v := low TO high`
must be assignment compatible with `v`, not merely comparable, so a wider or
real bound is a compile-time error. `low` is evaluated before `high`, as the
report says. A loop ends before a step that would pass `high` (2026-10-14,
with the unsigned types), so one up to `MAX` of its type ends, and `v` keeps
the last value it had in the body.

### Declarations after procedures (decided and implemented, Phase 11 A22, 2026-09-25)

`CONST`/`TYPE`/`VAR` sections may follow procedures, not only precede them.
Declare-before-use is unchanged; a late declaration may not hide a name
visible from an enclosing scope; a `POINTER TO` base must come before the
next procedure. `-strict` rejects it.

### Variable initializers (decided and implemented, Phase 11 A23, 2026-09-26)

`VAR a, b: T := e;` - an assignment of `e` to each variable, evaluated once
per variable, before the body (locals on every entry), in declaration order.
Any expression; it sees only names declared before its `:=`. `-strict` rejects
it.

### Record field initializers (decided and implemented, Phase 11 D17, 2026-09-26)

`RECORD x, y: INTEGER := e END` - the fields' defaults, assigned (each field
its own evaluation of `e`) whenever a record of the type is made: a variable,
`NEW`, a record inside one; not a copy. Base type's first. Any expression, but
none of a procedure's variables or procedures. Works across modules (`.sym`
writes `:= ..`). `-strict` rejects it.

### What traps, and what does not (Phase 11 C9)

The tables of trap statuses 2-21 (15 VAX/VMS only, 16-18 `Coroutines`', 19-20
`Tasks`', 21 the heap's hooks),
what ends a program silently, what nothing stops, and what is a
compile-time error. `poc -trap-location` (C7) prefixes every trap message
with `file:line:column:` and ends it with the procedure, "(in List.Insert)". Since Phase 12 step 1 (2026-09-27) a function that reaches
its `END` traps (12), a record assigned to a `VAR` parameter or `p^` whose
dynamic type extends its static type traps (13), both always, as the report
requires; `-range-checks` makes `SHORT`/`CHR` of a value that does not fit
trap (14). A bare `RETURN` in a function is a compile-time error.

### ASSERT (decided and implemented, 2026-09-25)

`ASSERT(x)` and `ASSERT(x, n)`, `n` an integer constant in 0..255, as in voc.
A failure prints "assertion failed (n)" and exits 10. A constant FALSE
condition is a compile-time error, so a constant one is a static check.
Always on.

### Nested procedures (implemented, Phase 11 step 8)

A nested procedure can use any enclosing procedure's variables, by
reference, through hidden pointer parameters (no static link). It can only
be called by name. `WITH` follows voc's rule for non-local pointers.

### External procedures

`PROCEDURE ["C"] Name*(...): T;` with no body declares an external
procedure. An optional second string gives the linkage name, emitted
verbatim and never mangled: `PROCEDURE ["C", "malloc"] AllocateBytes*(size:
SYSTEM.ADDRESS): SYSTEM.ADDRESS;`. `"VMS"` is lowered by the VAX backend only
(Phase 15 step 5), which refuses `"C"`. A `["VMS"]` procedure takes each
argument as its formal says (Phase 17 step 5): a value one of a longword or
less by value, a `VAR` or `x-` one by reference (`x-` from a copy when it is
not a variable of its type; an `x-` `ARRAY OF SYSTEM.BYTE` takes any actual),
an open `ARRAY OF CHAR` by a `CLASS_S` descriptor; a wider value parameter is
an error, and `NIL` omits a by-reference or descriptor argument.
`tools/sdloberon` generates such declarations, constants and records from
`STARLETSD.TLB` into `rtl/vax/vms` (`doc/developer/vms-sdl-interfaces.md`, part 2).
An external is never a procedure value, but `SYSTEM.VAL(SYSTEM.ADDRESS, E)`
is its address (2026-10-15), for `qsort`'s comparison or `CLI$DCL_PARSE`'s
`LIB$GET_INPUT`.

### External variables (decided and implemented, 2026-10-28)

`VAR ["C", "environ"] environment-: SYSTEM.ADDRESS;`, the attribute before
each declaration of a module's `VAR` section: storage another object
defines, read, written and passed in place under its linkage name (the
second string, the list then one identifier; else each identifier's own),
never mangled. poc allocates, zeroes and initializes nothing, and it is
not a collector root, so a traced `POINTER TO` anywhere in its type is an
error (`SYSTEM.PTR`, `ADDRESS` and procedure types are not); a local one
or an initializer is an error. LLVM takes `"C"`, the VAX `"VMS"`. The
`.sym` file keeps the attribute, and an importer uses the linkage name.
`-strict` rejects it.

### `-strict` (decided and implemented, Phase 11 B2, 2026-09-25)

`poc -strict` makes each extension above an error in the command-line module's
own source (not in its imports). `make check-strict`, run by `make check`,
applies it to all of `src/`. Found with it and fixed for everyone: a guard,
`IS` or `WITH` on a pointer must name a pointer type, and `=`/`#` compare only
related pointers and procedure values of one type.

### Read-only parameters (decided and implemented, 2026-10-05)

voc's `x-` formal parameter (by reference, read-only; Oakwood 5.13 recommends
against it), adopted with the user 2026-10-05 for `OutStr`/`InStr` (`PLAN.md`,
"Ongoing library enhancements" and "Ongoing language enhancements"). poc's
takes any actual - a variable, a constant (a string included), or another
expression - where voc's takes only a variable (err 122). Assigning to it, or
passing it as a `VAR` actual or a `VAR` receiver, is a compile-time error;
`x*` and `VAR x-` are errors. One of at most 16 bytes is passed by value, a larger one
or an open array by reference, decided from the formal's type alone; as in
Ada, a program may not rely on which. `-strict` rejects the mark, and poc's
own source does not use it.

### Underscores and dollar signs in identifiers (decided and implemented, Phase 11 A25, 2026-09-26)

Both, anywhere a letter may be, first included, for VMS names such as
`SS$_NORMAL` and `DSC$W_LENGTH` in modules of constants generated from
STARLET. `-strict` rejects them. The backend's own names contain `-` so they
never match a user's.

### Hexadecimal constants as 64-bit patterns (decided and implemented, Phase 12 step 3, 2026-09-27)

As in voc: a hexadecimal constant of 16 significant digits, the first above
7, is the negative 64-bit value it spells (`0FFFFFFFFD76AA478H` is
-680876936, a `LONGINT`). More digits is an error. `-strict` rejects it.

### Text after the module's end (decided and implemented, Phase 12 step 3, 2026-09-27)

poc reads nothing after the period of `END M.`, as Oberon compilers do: an
Oberon system text keeps its fonts there. Not an extension.

### Record and array literals (decided and implemented, Phase 14, 2026-10-03)

`Point{x := 1, y := 2}`, `Vector{1, 2, 3}`: a named record or fixed array
type and its elements, record ones named, array ones positional or indexed
(`[48..57]: 1`, labels as a `CASE`'s, each index once); a nested
literal may leave out its type name. Made as a variable is (zeroed, every
default), then the elements assigned in the order written. No literal of a
type with a field hidden or read-only where it is written. `CONST origin* =
Point{x := 0, y := 0}` when every element and omitted default is constant:
read-only, folded through selectors, written whole to the `.sym` file, as
are constant field initializers. `-strict` rejects it. The LLVM backend
makes a literal in a stack slot of the function's entry block; a structured
constant is a private constant global of each module that uses it.

### Unsigned integer types (decided 2026-10-08, implemented 2026-10-14; Phase 19, candidate 5)

`SYSTEM.CARD8`, `CARD16`, `CARD32` and `CARD64`, 0..2^n - 1 in exactly n
bits under both size models, and `SYSTEM.CARD`, as wide as `ADDRESS`, a type
of its own. A family apart from the signed integers, included in `REAL`:
mixing the two is an error, and `SYSTEM.VAL` (which zero-extends a CARD) or
the predeclared `VAL` the way across; `LONG` and `SHORT` within it. A non-negative constant that
fits is usable with them (with `c` a `CARD8`, `c + 300` is a `CARD16`); one
above `MAX(HUGEINT)` only as a hexadecimal pattern. Arithmetic wraps, unary
minus is allowed, `ABS` is the identity; comparison, `DIV` and `MOD` are
unsigned, and `ASH` and `LSH` shift in zeros. `Out`, `Err` and `OutStr` have
`Card` and `CardHex`, `In` and `InStr` `Card`; `Err`'s name their type
through `CardinalTypes`, whose `rtl/voc` twin Stage 0 compiles. `-strict`
rejects them. The VAX backend has them too (Phase 17;
`vax-macro32-backend.md`, section 20).

### Predeclared unsigned types (decided and implemented 2026-11-01)

`SHORTCARD`, `CARDINAL`, `LONGCARD` and `HUGECARD`: as many bits in each size
model as `SHORTINT`..`HUGEINT`, four new types under every rule of the
`SYSTEM.CARDn`, which they mix with by inclusion. `LONG`, `SHORT` and a
constant's widening stay among these names. Predeclared `VAL(T, x)`, on
integers of either family, gives `SYSTEM.VAL`'s bits with no import, traps a
value that does not fit under `-range-checks`, refuses a constant that does
not, and is itself a constant. `.sym` writes `VAL(CARDINAL, k)`. `In` and
`InStr` get `HugeCard`. `-strict` rejects all five. The VAX backend has
them too (`doc/developer/predeclared-unsigned-types.md` has the plan).

### Indexing a string constant (decided and implemented 2026-11-19)

A string constant of m characters, own or imported, is a read-only `ARRAY
m+1 OF CHAR` when indexed: `s[k]` with `k` constant is a `CHAR` constant
(`CONST`, `CASE` labels), `s[i]` is index-checked (trap 2), `LEN(s)` is
the constant m+1. Not a variable; a `41X` constant or a literal takes no
index. No `.sym` change. `-strict` rejects it. Both back ends.

### Threads and signal handlers (decided 2026-11-13; Phase 19, candidate 7)

A program has one thread and must not start another, from C either: the
collector scans only the main stack, the heap has no locks, and the
runtime modules keep global state. A `Platform` signal handler gets the
AST rule (`vax-macro32-backend.md` section 22) and, on LLVM, no `NEW`: it
sets the program's own variables, which the main line reads by
`SYSTEM.GET` (volatile; a plain read in a loop is hoisted at `-opt 1` and
up). Documentation only; nothing checks it
(`doc/research/concurrency-survey.md` has the survey).

### Coroutines (decided 2026-11-13; Phase 19, candidate 7)

A runtime module with Oakwood's `Init`/`Transfer`, plus `Free` and
`DefaultStackSize`; implemented on both back ends (`doc/developer/coroutines.md`).
Fixed stacks rounded to pages, with a guard page, a floor (LLVM 16 KiB, VAX
8 KiB) and a recommended size (256 KiB, 32 KiB). The collector scans every
suspended stack. Traps 16 (a body returned), 17 (misuse: a freed or
uninitialized target, freeing the running or `main`'s, `Transfer` in a
finalizer, a signal handler or an AST) and 18 (no memory for a stack,
always); none has a `-trap-location`. A blocking call stops them all;
switching out of a C callback is allowed only if it is resumed and returns
first; nothing may unwind across a switch.

### Tasks (decided 2026-11-14; Phase 19, candidate 7)

A runtime module over `Coroutines`, the same Oberon on both back ends,
implemented (`doc/developer/tasks.md`; the User's Guide's chapter 12;
probes in `concurrency-survey.md` section 10). A task is a `TaskDesc` extension with an
exported `Run`; nothing preempts; the program ends with the main body,
abandoning tasks. Mesa conditions, mutexes, channels of extensible records,
a receive-only `Select`, `After` as a timeout channel. `Post` only sets
flags, for signal handlers and ASTs; the idle wait is `poll` and a
self-pipe on POSIX, `$HIBER`/`$WAKE` and its own `$SETIMR` on VMS (never
`$CANWAK`), replaceable by `SetIdleStep` (which must watch
`WakeDescriptor()`). `Sleep` waits at least its time. `AwaitReadable`
and `AwaitWritable` are POSIX's (VMS: trap 20; a `$QIO`'s AST posts
instead); `AwaitReadableFor`/`AwaitWritableFor` add a time limit and
return whether the descriptor became ready, the task in both the
descriptor list and the timers until one ends the wait (decision 15,
2026-11-15). `TaskInput`'s `Char`/`Line` read standard input as a task
(never mixed with `In`); on a VMS terminal Out's and Err's lines break
through its pending read (`IO$M_BREAKTHRU`), and a disk file's RMS read
still stops every task. Traps 19 (all blocked, no timer, descriptor or `Await`) and 20
(misuse); on VMS no AST-level check (its cost), so a
blocking call in an AST is undefined.

## File names that differ only in case (decided with the user 2026-12-01)

No two file names may differ only in case: macOS's default file system
ignores case, as VMS does. This holds for tracked files and for what a
build or fixture writes: two files in one directory (`callback.o` and
`Callback.o`, from a program and a module it imports), and a file and a
module poc looks for from its directory, since poc tries the current
directory before the import path (`ModuleInterface.OpenFound`), so a
program `texts.mod` importing `Texts` would find itself. Nor may a
module's file (source, `.sym`, C part, object, MACRO-32) be named, but
for case, like any module of the runtime (`rtl/llvm`, `rtl/vax`),
whether or not it imports that module. `tools/check-file-names`, run by
`make check`, checks both for what git tracks or would track. A program that
exercises module `M` is named `MUse.mod` (`TextsUse.mod`), as the VAX
fixtures' copies already are; one that does not is named for what it
tests (`realarithmetic.mod`, not `reals.mod`). The one exception is a
test of case itself, which writes such files into a directory it makes
and skips that part where the second would overwrite the first
(`vax-build`'s `VAXCASE.mod` and `VaxCase.mod`, `PLAN.md` bug 14).

## Branches (decided with the user 2026-11-16)

Work goes on `main`; there is no long-lived dev branch. `main` already
holds only checked work, since nothing is committed before `make check`
on atla and the gate on cymoril, artos and alerik pass, and releases come
from tags. Work of several commits, or a session working while another
commits here, goes on a feature branch in its own worktree (`git
worktree add ../Peaseblossom-<topic> -b <topic>`), merged into `main` when
done, as `vax`, `vax-obj` and the Tasks work were: a branch in the same
checkout does not separate two sessions (on 2026-11-16 two sessions'
`PLAN.md` edits met in one tree). Two worktrees' gates at once compete
for the VMs and the VAX guest's two accounts, so run one at a time.
A dev branch fast-forwarded to `main` after rackhir passes would be
added only if `main` should come to mean "passed on rackhir too".

## Project state

Phases 0-15 of `PLAN.md` are complete (records in `doc/history/phases/` and
`doc/history/phase-11-inventory.md`): poc compiles itself through the LLVM backend
(Stage 1 and Stage 2 reach a fixed point), and **Peaseblossom 0.1.0 was
released on 2026-10-03** (tag `v0.1.0`, a GitHub release with the tarball
and packages for Fedora, FreeBSD, OpenBSD and NetBSD; Phase 13: `make
install`, the seed, `make dist`, `doc/users-guide.md`,
`doc/reference-guide.md`, `doc/poc.1`, `packaging/`; `doc/developer/DEVELOPER.md`
says how a release is made). Phase 14 added record and array literals
and structured constants (closed 2026-10-04; `doc/history/phases/phase-14.md`),
released with four fixes as **Peaseblossom 0.2.0 on 2026-10-04** (tag
`v0.2.0`, made as `doc/developer/DEVELOPER.md` section 7 says). Read-only
parameters, `OutStr` and `InStr`, and one fix, from `PLAN.md`'s
"Ongoing" sections, were released as **Peaseblossom 0.3.0 on
2026-10-05** (tag `v0.3.0`; the record is in
`doc/history/phases/phase-15.md`, "Peaseblossom 0.3.0"), and **0.3.1**
followed the same day with one fix (`-install-library` over a copy an older
poc wrote; tag `v0.3.1`). Libraries that record
their link arguments, C++ parts, a complete `-help`, the documents as
HTML and PDF, and a fix were released as **Peaseblossom 0.4.0 on
2026-10-06** (tag `v0.4.0`; the record is in
`doc/history/phases/phase-15.md`, "Peaseblossom 0.4.0"), and **0.4.1**
followed the same day with one fix (`ORD` of a
`SET` under `-OC`; tag `v0.4.1`). Objects reused when up to date,
`SYSTEM.ADDRESS` and an integer type of its width included in each other,
`-lto` on 32-bit NetBSD, and two fixes were released as **Peaseblossom
0.5.0 on 2026-10-09** (tag `v0.5.0`; the RPM's `%changelog` lists them).
The unsigned integer types (`SYSTEM.CARD8`..`CARD64`, `SYSTEM.CARD`), the
new end of a `FOR` loop (both in "Language extensions beyond
Oberon2.pdf"), `make doc-all` and three fixes were released as
**Peaseblossom 0.6.0 on 2026-10-14** (tag `v0.6.0`; the record is in
`doc/history/releases.md`, "Peaseblossom 0.6.0").
Phase 15, the VAX/VMS MACRO-32 backend, writes MACRO-32 for Phase 8's
slice, each fixture reviewed by the user, assembled and mostly run on the
SIMH VAX (closed 2026-10-08, on the `vax` branch;
`doc/history/phases/phase-15.md`). Phase 16 runs poc's output on
VAX/VMS with a minimal runtime (`rtl/vax`), and poc built for the VAX
compiles itself there to a fixed point (V1 = V2 = V3, `make vax-stages`;
closed 2026-10-12, on the `vax` branch; `doc/history/phases/phase-16.md`).
Phase 17 gives VMS libraries poc builds as object libraries and
shareable images - `POCRTL` (the runtime), `VMSDEF` (generated from
STARLET) and `VMSLIB` (twelve modules over VMS's own libraries, ASTs
among them) - and the kits that install poc on a VMS site (closed
2026-10-16, on the `vax` branch; `doc/history/phases/phase-17.md`).
Phase 18 has poc write VAX/VMS object files itself, MACRO's byte for
byte, with traceback and debugger records (`-g`), objects the default on
VMS and MACRO-32 kept as `-vax-macro32`, and poc rebuilt on the guest
from its own objects to a fixed point with no `MACRO` but `PocRtl.mar`'s
(closed 2026-10-21, on the `vax-obj` branch, from `main` at `10598f0`;
`doc/history/phases/phase-18.md`), and merged into `main` on 2026-10-21
(`f859581`). 15-18 are the VAX/VMS
work, 19 further extensions, 20 voc's library modules. `vax`
was merged into `main` on 2026-10-17 (a fast-forward, at `7ec6468`), and
new work goes on `main`. The VAX/VMS back end
(Phases 15-17), `make install-vax` and the `peaseblossom-vax` packages,
options after the file name, `SYSTEM.VAL(SYSTEM.ADDRESS, E)` of an
external procedure and the runtime module `Directories` were released as
**Peaseblossom 0.7.0 on 2026-10-17** (tag `v0.7.0`, with the two VAX/VMS
kits; the record is in `doc/history/releases.md`, "Peaseblossom 0.7.0").
Phase 18, the `-emit-` options given together and `make check-o2` were
released as **Peaseblossom 0.8.0 on 2026-10-21** (tag `v0.8.0`, with the
kits; the
record is in `doc/history/releases.md`, "Peaseblossom 0.8.0"). poc in far
less memory, most of all on VAX/VMS (`doc/developer/vms-memory-results.md`),
was released as **Peaseblossom 0.9.0 on 2026-10-24** (tag `v0.9.0`, with
the kits; the record is in `doc/history/releases.md`, "Peaseblossom
0.9.0"). Object files on the command line, external variables, the VAX
link's options from `-link` and `.opt` files, and one fix were released as
**Peaseblossom 0.10.0 on 2026-10-28** (tag `v0.10.0`, with the kits; the
record is in `doc/history/releases.md`, "Peaseblossom 0.10.0"), and
**0.10.1** followed the same day with one fix (a library's manifest
records which of its modules allocate; tag `v0.10.1`). The predeclared
unsigned types
and `VAL`, libraries without a shared object, a function called as a
statement refused, and four fixes were released as **Peaseblossom 0.11.0
on 2026-11-02** (tag `v0.11.0`, with the kits; the record is in
`doc/history/releases.md`, "Peaseblossom 0.11.0"), and **0.11.1** followed
on 2026-11-06 with one fix (a string literal in an array index; tag
`v0.11.1`), and **0.11.2** on 2026-11-07 with `BUILDVIAOBJ.COM` in the
VAX/VMS base kit (tag `v0.11.2`). The runtime modules `Coroutines`
and `Tasks`, Debian packages and the examples kit were released as
**Peaseblossom 0.12.0 on 2026-11-15**, and `Tasks`' timed descriptor
waits and the examples' source kit as **0.13.0** the same day, and
**0.13.1** on 2026-11-16 with one fix (memcheck follows coroutines'
stacks), and the runtime module `StopRequests` and five fixes as
**0.14.0** the same day, and indexing a string constant, `In.Peek`,
`OutStr`'s `At` twins, `-march=i686` for 32-bit x86 Linux and seven
fixes as **0.15.0** on 2026-11-20, and `NEW` always trapping 11 with
out-of-memory hooks, the heap growing to its ceiling and giving up after
futile collections, arguments a command does not take reported, and
five fixes as **0.16.0** on 2026-12-02, and `poc -show-module` and
`-verbose`'s two levels as **0.17.0** on 2026-12-03, and compiling much
faster, most of all on VAX/VMS, and two fixes as **0.18.0** on
2026-12-08, and `Out.Hex` as voc 5.4.3's, `HexDigits`, one fix and
Stage 0 built with voc 5.4.3 as **0.19.0** the same day, and
`poc -check -index`, parser recovery and two fixes as **0.20.0** on
2026-12-12, and the runtime module `FileNames`, `Directories` in the
host's syntax with its listing, the heap's settings from the environment
and one fix as **0.21.0** on 2026-12-16, and large arrays and records
copied by `memmove` (a new calling convention for large value parameters
in the LLVM back end) and one fix as **0.22.0** on 2026-12-22, and the
LLVM runtime's collector with its big free blocks in bins and a mark
stack that grows, and `NEWS.md`, as **0.23.0** on 2026-12-23 (tags
`v0.12.0`, `v0.13.0`, `v0.13.1`, `v0.14.0`, `v0.15.0`, `v0.16.0`,
`v0.17.0`, `v0.18.0`, `v0.19.0`, `v0.20.0`, `v0.21.0`, `v0.22.0`,
`v0.23.0`; the records are in
`doc/history/releases.md`). Bugs found by using poc on other programs are
fixed as they come (`PLAN.md`, "Ongoing bug
fixing"), and the runtime-library additions and language extensions it
shows are wanted are made the same way (`PLAN.md`, "Ongoing library
enhancements" and "Ongoing language enhancements"). The phases were renumbered twice on 2026-10-02, and older
records keep the old numbers (`PLAN.md`, Phase 13).
`doc/history/project-history.md` has the earlier account; `src/front/README.md`
lists the front-end modules.

The User's Guide's examples are files under `doc/examples/`, checked by
`tools/guide-examples` (fixture `doc-users-guide`): change one with the
guide, and run `tools/guide-examples update` after a change to what poc
prints. The Reference Guide's runtime chapter is generated from `rtl/llvm`
by `tools/rtl-reference` (fixture `doc-reference-guide`): after changing a
runtime module's interface or comments, run `tools/rtl-reference update
doc/reference-guide.md rtl/llvm <scratch dir>` with `build/bin` on `PATH`.
