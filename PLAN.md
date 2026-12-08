# PLAN.md — Peaseblossom (poc) Development Roadmap

## Context

Peaseblossom is a from-scratch Oberon-2 compiler (`poc`) with two eventual
targets: an LLVM backend (32/64-bit) and a bespoke backend for VAX/VMS
5.5-2. The repository currently has only `README.md`, `AGENTS.md`,
`LICENSE`, and `.gitignore` — no compiler source exists yet. This plan
turns that into a concrete, phased build order so work can proceed
incrementally with a clear test story at every step, rather than
attempting the whole front end and both backends at once.

The plan is grounded in:
- `Oberon2.pdf` as the authoritative language spec (see `AGENTS.md` for why
  it supersedes `Oberon2-Report.pdf`).
- Vishap Oberon (`voc`), used two ways: as the **bootstrap compiler**
  (poc's own Oberon-2 source has to be compiled by *something* before poc
  exists) and as an **architectural reference / testing oracle** (its
  pipeline shape and test-harness style are good templates, without reusing
  its code or its terse naming).
- Four sequencing/architecture decisions already made (below), plus three
  follow-up decisions made while reviewing this plan (also below).

### Decisions locked in

| Decision | Choice |
|---|---|
| Implementation language for `poc` | **Oberon-2, self-hosted** — bootstrapped via `voc` until poc can compile itself |
| LLVM integration | Emit textual LLVM IR (`.ll`), shell out to `llc`/`clang` — no LLVM API bindings |
| VAX/VMS backend | Phase 15 emits MACRO-32 assembly text only (hand-reviewed, non-executable); assembling/linking/running under VMS 5.5-2 (SIMH or real hardware) was deferred at first and is now Phase 16, ending with poc bootstrapping itself on VAX/VMS; Phase 17 adds VMS library/module support, and Phase 18 has poc write `.OBJ` files itself instead of MACRO-32 text |
| Backend sequencing | Shared front end first → LLVM backend to full parity → VAX/VMS backend |
| GC strategy | Bespoke mark-sweep collector (mirrors voc's approach; reuses the type descriptors already needed for `IS`/dispatch; no external C dependency) |
| Minimal stdlib for first runnable milestone | A minimal `Console`-style print-a-string module first; fuller Oakwood-style `Out`/`In` added later as fixtures need formatted output |
| Module interface mechanism | Textual, DEFINITION-like format (Appendix D4 style) — reuses the Lexer/Parser, is diffable in golden-file tests, yields a `showdef`-equivalent for free |
| LLVM-backend portability targets | Linux, NetBSD, OpenBSD, FreeBSD — a stated goal, not just 32/64-bit word size; the `rtl/llvm` platform layer must not assume Linux-only behavior |

### Naming convention

Use descriptive Oberon-2 identifiers throughout poc's own source —
**not** voc's terse module-name style (`OPS`, `OPP`, `OPT`, `OPB`, `OPV`,
`OPC`, `OPM`). Every module name below spells out its role
(`Lexer.Mod`, `SemanticActions.Mod`, `LLVMCodeGenerator.Mod`, …), and the
same applies to procedure/variable names within them.

### Bootstrap terminology

- **Stage 0**: `voc` compiles poc's own source into a working `poc`
  binary. This is load-bearing infrastructure through Phase 10, not just
  a reference — until Stage 1 exists, there is no other way to build poc.
- **Stage 1**: the Stage-0-built `poc` compiles poc's own source again.
- **Stage 2**: Stage-1's `poc` compiles poc's own source a third time.
  Stage 1 and Stage 2 output should match (modulo embedded
  timestamps/paths) — the classic self-hosting fixed-point proof.
- **Constraint**: until Stage 1 is reached, poc's own source must use only
  strict `Oberon2.pdf` syntax/semantics — none of voc's extensions
  (`-` read-only value params, `HUGEINT`, `SYSTEM.ADDRESS`/`INT8..64`/
  `SET32/64`). Otherwise Stage 1 could never recompile poc's own source
  until poc *also* implemented those same extensions. (Peaseblossom later
  adopted `HUGEINT` itself as a *target*-language extension — see
  AGENTS.md, "Language extensions beyond Oberon2.pdf" — implemented as
  ordinary Oberon-2 code in `Types.Mod` that registers the identifier;
  poc's own source never declares a variable of type `HUGEINT`, so this
  constraint still holds.)

## Directory layout

```
src/
  front/
    Lexer.Mod              -- §3 vocabulary: tokens, numbers, strings, char consts, nested comments
    Diagnostics.Mod        -- error/warning reporting, source positions
    CompilerOptions.Mod    -- option bitset, target selection (voc-style before/after-filename flag semantics);
                              unlike voc, must support an output-directory flag so build artifacts
                              (objects, executables) can be written somewhere other than the cwd
    SyntaxTree.Mod         -- AST node representation
    SymbolTable.Mod        -- Object/Type/Scope model; Insert/Find/OpenScope/CloseScope
    Types.Mod              -- type representations + Appendix A predicates (see Phase 6)
    ConstantEvaluator.Mod  -- compile-time constant folding (§5, array lengths, CASE labels, SET literals)
    Parser.Mod             -- recursive-descent grammar (Appendix B)
    SemanticActions.Mod    -- parser-driven tree construction + incremental type-checking
    PredeclaredProcedures.Mod -- semantic (arity/type) rules for ABS..NEW (§10.3); lowering lives in backends
    MemoryLayout.Mod       -- size/alignment/offset pass, target-word-size abstraction
    ModuleInterface.Mod    -- textual DEFINITION-style module interface read/write (Phase 7)
  back/
    llvm/
      LLVMTypes.Mod          -- Oberon type -> LLVM type + type-descriptor/ProcTab/BaseTypes layout (App. D5)
      LLVMCodeGenerator.Mod  -- tree walk -> textual .ll
      LLVMToolchainDriver.Mod -- shells to llc/clang, 32-bit/64-bit target triples
    vax/
      VaxTypes.Mod           -- VAX word-size/alignment/descriptor layout (hand-designed, no LLVM analogue)
      VaxCodeGenerator.Mod   -- textual MACRO-32 emission
      VaxToolchainDriver.Mod -- stub only; no assemble/link/run (Phase 15)
  driver/
    Poc.Mod                -- main program; CLI parsing (`poc options {files {options}}`, voc-style)
rtl/
  llvm/
    GarbageCollectedHeap.Mod -- bespoke mark-sweep GC (Phase 9)
    ModuleTable.Mod          -- loaded-module/root registry (Phase 9)
    Console.Mod              -- minimal print-a-string I/O (Phase 10)
    Platform.Mod             -- Chdir/CWD/GetEnv/PID/Unlink/System - voc-compatibility, not Oakwood (Phase 10)
    Files.Mod                -- File/Rider I/O - voc-compatibility + Oakwood basic module overlap (Phase 10)
    Modules.Mod              -- ArgCount/GetArg - voc-compatibility (Phase 10)
    Out.Mod, In.Mod          -- Oakwood basic modules, also a poc-own dependency (Phase 10)
    Strings.Mod, Math.Mod, MathL.Mod -- remaining Oakwood basic modules (Phase 10)
    Err.Mod                  -- Out on standard error, not Oakwood (Phase 11 A26)
    FormattedOutput.Mod      -- the formatting Out and Err share, by descriptor (Phase 11 A26)
    FormattedText.Mod        -- the text of Out's numbers, shared with OutStr ("Ongoing library enhancements")
    OutStr.Mod, InStr.Mod    -- Out's output into a string, In's input from one ("Ongoing library enhancements")
    FormattedInput.Mod       -- the tokens In and InStr read, over a Source ("Ongoing library enhancements")
    FileDescriptorOutput.Mod -- write(2)/isatty under them, apart so voc compiles the rest (Phase 11 D11)
  voc/
    FileDescriptorOutput.Mod -- the same over voc's Platform, for Stage 0's Err (Phase 11 D11)
  vax/                        -- deferred stubs only until Phase 16 (minimal runtime), Phase 17 (libraries)
test/
  conformance/<feature>/{*.mod, test.sh, expected}
  testenv.sh, testresult.sh  -- voc-inspired golden-file harness, generalized over backend
tools/
  bootstrap/                 -- stage0/stage1/stage2 build scripts
```

## Phase-to-report-section map

| Phase | Report scope | New modules | Backend | Bootstrap |
|---|---|---|---|---|
| 0 | — (scaffolding) | `tools/bootstrap`, test harness | none | voc |
| 1 | §3 Vocabulary | `Lexer`, `Diagnostics` | none | voc |
| 2 | Appendix B skeleton | `SyntaxTree`, `Parser`, `SemanticActions` (stub) | none | voc |
| 3 | §4, §5, §6.1 | `SymbolTable`, `Types` (basic), `ConstantEvaluator` | none | voc |
| 4 | §6.2–§6.5 | `Types` (composite), `MemoryLayout` | none | voc |
| 5 | §7, §8, §9 (minus WITH/dispatch) | `SemanticActions` (expr/stmt) | none | voc |
| 6 | §10, WITH, Appendix A | `PredeclaredProcedures`, `SemanticActions` (procs) | none | voc — front end feature-complete |
| 7 | §11, Appendix D4 | `ModuleInterface` | none | voc |
| 8 | LLVM vertical slice | `LLVMTypes`, `LLVMCodeGenerator`, `LLVMToolchainDriver`, `rtl/llvm` (minimal) | LLVM | voc |
| 9 | LLVM full parity | Appendix D5 descriptors, REAL/SET codegen, GC, dispatch, open arrays | LLVM | voc |
| 10 | Oakwood library + voc-compatibility + Appendix C | `rtl/llvm` (`Console`, `Platform`, `Files`, `Modules`, `Out`, `In`, `Strings`, `Math`, `MathL`), `SYSTEM` lowering | LLVM | voc → **Stage 1/2 bootstrap** |
| 11 | Open design questions and TODO backlog | `ASSERT`, `-g` debug metadata, `Err`, chosen language extensions, constant-folding and `.sym` fixes | LLVM | poc (self-hosted) |
| 12 | Library/module support beyond Phase 10 | voc-option triage, static/dynamic library building, voc module inventory, voc's runtime modules and finalization | LLVM | poc (self-hosted) |
| 13 | Packaging and documentation | `make install`, the bootstrap seed, `make dist`, OS packages, the User's and Reference Guides, `poc(1)` | LLVM | poc, or the seed with clang alone |
| 14 | Record and array literals, structured constants | `T{...}` through `SyntaxTree`, `Parser`, `SemanticActions`, `ConstantEvaluator`, `ModuleInterface` and `LLVMCodeGenerator` | LLVM | poc (self-hosted) |
| 15 | MACRO-32 | `VaxTypes`, `VaxCodeGenerator`, `VaxToolchainDriver` (stub) | VAX (scoped, unverified) | poc (self-hosted) |
| 16 | Running on VAX/VMS | `VaxToolchainDriver` (real), `rtl/vax` (minimal), VAX backend widened to what poc's own source needs | VAX (assembled, linked, run) | poc on VAX/VMS compiles itself |
| 17 | Library/module support on VAX/VMS | VMS libraries (object, shareable), ported Oberon modules, native VMS libraries, AST support | VAX | poc on VAX/VMS |
| 18 | Direct VAX/VMS object files | `VaxInstruction`/encoder, `VaxObjectWriter` (`.OBJ`), debug/traceback records | VAX (no assembler in the loop) | poc on VAX/VMS |
| 19 | Further extensions to Oberon-2 | whichever other extensions it adopts | both | poc (self-hosted) |
| 20 | voc's library modules | the chosen modules of voc's `src/library` | LLVM | poc (self-hosted) |

## Phase details

### Phase 0 — Scaffolding & bootstrap harness
Set up `src/`, `test/`, `tools/bootstrap/`. Write the golden-file harness
(`testenv.sh`/`testresult.sh`), generalized from voc's `diff -b expected
result` pattern but parameterized over a backend variable so the same
`test.sh` can later run against LLVM and (informally) VAX. First test:
compile a "hello" fixture with `voc` directly to validate the harness
plumbing before any poc code exists.

### Phase 1 — Lexer & Vocabulary (§3)
`Lexer.Mod` + `Diagnostics.Mod`; `Poc.Mod` gains a `-dump-tokens` mode.
Covers identifiers, integer/real/hex numerals, strings, char constants,
and **nesting** comments (comments containing comments — a real wrinkle
worth dedicated fixtures).
**Testing**: token-stream golden files for canonical §3 snippets; negative
fixtures for malformed nested comments/unterminated strings, cross-checked
against voc's error behavior on the same inputs.

### Phase 2 — Grammar skeleton (Appendix B), syntax only
`SyntaxTree.Mod`, `Parser.Mod`, `SemanticActions.Mod` (stub — builds an
untyped tree, no checking). `Poc.Mod` gains `-check-syntax`.
**Testing**: syntax accept/reject suite — every report example from §4–§11
must parse; deliberately mutated/broken variants must be rejected. First
point where poc can be pointed at its own Phase-1/2 source as a syntax
robustness smoke test (not a correctness check).

### Phase 3 — Declarations, scope, basic types (§4, §5, §6.1)
`SymbolTable.Mod` (Object/Type/Scope, Insert/Find/Open/CloseScope),
`Types.Mod` seeded with the numeric-type inclusion hierarchy
(`LONGREAL⊇REAL⊇LONGINT⊇INTEGER⊇SHORTINT`), `ConstantEvaluator.Mod`.
`SemanticActions.Mod` starts populating scopes, resolving qualidents,
enforcing export marks `*`/`-`, and forward `POINTER` declarations.
**Testing**: ASSERT-based fixtures per basic type and per scoping rule.
Cross-module export-visibility tests are explicitly **deferred to Phase
7** (need `ModuleInterface.Mod` first) — don't fake multi-module linking
before then.

### Phase 4 — Composite types (§6.2–§6.5)
Extend `Types.Mod` with array compatibility, record extension/base-type,
pointer-to-NIL default init, procedure-type equality via matching formal
parameter lists. Introduce `MemoryLayout.Mod` now (not deferred to
codegen) — `SIZE()`, open-array dope-vector bookkeeping, and record-offset
diagnostics all need real sizes even in a codegen-free front end, and this
forces 32-bit/64-bit width-handling discipline into the type model from
day one (voc's `History.md` explicitly warns about retrofitting this).
**Testing**: the report's own `Node`/`CenterNode`/`Tree` example family as
fixtures; ASSERT computed sizes/offsets against hand-derived values for
both a 32-bit and a 64-bit target model.

### Phase 5 — Variables, expressions, statements (§7, §8, §9 minus dispatch/WITH)
`SemanticActions.Mod` grows to implement the Appendix A
**expression-compatible operator table** as an explicit table-driven
function (a direct port of the table on p.21 of `Oberon2.pdf`, not ad hoc
per-operator code), assignment-compatibility, designators including type
guards `v(T)`, and IF/CASE/WHILE/REPEAT/FOR/LOOP+EXIT/RETURN. WITH's
type-test-and-guard form is held back to Phase 6 since it shares machinery
with type-bound-procedure dispatch.
**Testing**: the largest fixture set, drawing on the report's inline
examples throughout §8–§9 wrapped in ASSERT.
**Milestone**: `poc -check` should type-check almost any single-module
Oberon-2 program.

### Phase 6 — Procedures, type-bound procedures, predeclared procedures, WITH (§10)
Parameter matching per Appendix A — note `Oberon2.pdf`'s stricter
"identical" wording (vs. the older report's "must match") for
forward-declaration/redefinition parameter lists, flagged in `AGENTS.md`;
enforce "identical," not just "compatible". `PredeclaredProcedures.Mod`
implements arity/type rules for the full §10.3 set — semantic checking
only, lowering deferred to the backend. Type-bound procedures: receivers,
override checking, `r.P^` base-dispatch syntax.
**Testing**: the report's `Tree`/`CenterTree`/`Node` family end-to-end;
negative tests for mismatched override parameter lists.
**Exit gate**: a checklist pass against every Appendix A definition (same
type, equal types, type inclusion, type extension, assignment compatible,
array compatible, expression compatible, matching formal parameter lists)
confirming each has a corresponding function in `Types.Mod`/
`SemanticActions.Mod` and at least one positive/negative fixture.

**External procedure declarations (FFI)**: this is also the natural home
for a language extension not in `Oberon2.pdf` — declaring a procedure
heading as implemented externally (e.g. in C), needed for both the
Linux/BSD C-interop case and the eventual VAX/VMS Calling Standard case
(see `AGENTS.md`, "External procedures"). Surface syntax is decided: a
bracketed string-list attribute right after `PROCEDURE`, body-less —
`PROCEDURE ["C"] Name*(...): T;`, or `PROCEDURE ["C", "malloc"]
AllocateBytes*(...): T;` to override the linkage name — following
Component Pascal/BlackBox's precedent for foreign procedure declarations.
`SymbolTable.Mod`/`SemanticActions.Mod` will need to record linkage
information (convention string, optional override name) on such
procedure declarations for both backends to consume.

### Phase 7 — Modules, symbol files (§11, Appendix D4)
`ModuleInterface.Mod`: read/write the textual, DEFINITION-style module
interface format. `SemanticActions.Mod` resolves imports against loaded
interfaces rather than re-parsing source. Module init statement sequence
represented in the tree (lowering to a generated init function/`main` is a
Phase 8 backend concern).
**Testing**: multi-module conformance tests — the Phase-3-deferred
cross-module export-visibility tests land here.
**Milestone**: front end is feature-complete against §3–§11 + Appendix A.
Attempt `poc -check` on poc's own front-end source tree (`Lexer` through
`ModuleInterface`) — parses and type-checks itself, still voc-built, no
codegen yet.

### Phase 8 — LLVM backend, first vertical slice

**Goal**: a hand-verifiable path from a single user module (plus a small,
fixed runtime module set) to a running native executable that prints
text — the first point `poc` produces an executable at all, on Linux and
at least one BSD.

**Done.** The full account - design, every step, what was found and
decided along the way, testing - is in `doc/history/phases/phase-08.md`, under
the same step numbers:

- **1.** Toolchain smoke test, no `poc` code involved.
- **2.** CLI and driver scaffolding
- **3.** Test harness generalization.
- **4.** `LLVMTypes.Mod`.
- **5.** Straight-line codegen: the smallest useful slice.
- **6.** External-procedure FFI lowering + `rtl/llvm/Console.Mod`.
- **7.** Control flow.
- **8.** Fixed-size arrays and records.
- **9.** Runtime traps.
- **10.** Ordinary procedure calls.
- **11.** Predeclared-procedure lowering.
- **12.** General multi-module user programs + program entry.
- **13.** Fixture promotion + portability verification.

### Phase 9 — LLVM backend, full language parity

**Goal**: every language construct `Oberon2.pdf` defines, compiling and
running correctly through the LLVM backend, on both 32-bit and 64-bit
targets, on Linux and at least one BSD — the point at which the *entire*
conformance suite (not just a hand-picked subset, as Phase 8 step 13
promoted) can compile+link+run+diff. Deliberately *not* the point poc can
compile itself — see Phase 10 below for why self-hosting is a separate,
later gate.

**Done.** The full account - design, every step, what was found and
decided along the way, testing - is in `doc/history/phases/phase-09.md`, under
the same step numbers:

- **1.** Runtime type descriptors (Appendix D5).
- **2.** REAL/LONGREAL arithmetic, literals, and conversions.
- **3.** SET constructors/operators, named STRING constants, and ARRAY-OF-CHAR/RECORD relational comparison.
- **4.** Bespoke mark-sweep GC (`rtl/llvm/GarbageCollectedHeap.Mod`, `ModuleTable.Mod`).
- **4a.** Hidden members in `.sym` files.
- **5.** `NEW` (fixed record/array), `POINTER`, `NIL`, `^` dereference, `IS`/type guards, and the `WITH` pointer guard.
- **6.** Type-bound procedures and dispatch.
- **7.** Open-array dope vectors.
- **8.** Complete `PredeclaredProcedures.Mod` lowering.
- **9.** 32-/64-bit parity sweep.
- **10.** Catching Up.

### Phase 10 — LLVM runtime library (voc-compatibility + Oakwood + Appendix C) + self-hosting

**Goal**: a real `rtl/llvm` module set, written in Oberon-2 and compiled by
poc itself, covering (a) every voc module poc's own source imports (`Out`,
`Modules`, `Files`, `Platform`), (b) the Oakwood basic modules (`In`, `Out`,
`Files`, `Strings`, `Math`, `MathL`; not `XYplane`/`Input`) and (c) the whole
of `SYSTEM` (Appendix C); then self-hosting, since poc's own source needs (a).

**Done.** The full account - design, every step, what was found and
decided along the way, testing - is in `doc/history/phases/phase-10.md`, under
the same step numbers:

- **1.** `Console.Mod`.
- **2.** `Platform.Mod`.
- **3.** `Files.Mod`.
- **4.** `Modules.Mod`.
- **5.** `Out.Mod`/`In.Mod` (Oakwood's own basic pair).
- **6.** `Strings.Mod`, `Math.Mod`, `MathL.Mod`.
- **7.** `SYSTEM` (Appendix C), full list.
- **8.** Self-hosting bootstrap.

### Phase 11 — Settling the open design questions and the TODO backlog

**Goal**: go back through everything the project has set aside - the
"Open design questions" section at the end of this file, the open
entries of `000-todo.org`, and every "not done" / "not scheduled" /
"undecided" / "revisit" note scattered through `PLAN.md` and `AGENTS.md`
- and give each item a verdict: **decided** (the decision written into
`AGENTS.md`/`PLAN.md` with the evidence it rests on, voc probed and the
report read, not assumed), **done** (implemented, with fixtures), or
**dropped** (with the reason). Nothing leaves this phase as "undecided".
It sits after Phase 10 - poc compiles itself, so a change to the front
end or the LLVM backend is now checked against a real bootstrap - and
before the library work of Phase 12, whose option triage and module
inventory would otherwise be built on unanswered questions.

**Done** (closed 2026-09-26; `doc/history/phase-11-inventory.md` lists every item
and its verdict). The full account - design, every step, what was found and
decided along the way, testing - is in `doc/history/phases/phase-11.md`, under the
same step numbers:

- **1.** Inventory and reconciliation.
- **2.** Known defects and unfinished corners.
- **3.** Run-time semantics.
- **4.** Can the collector do better than scanning the stack conservatively?
- **5.** Debugging support for `gdb` and `lldb`.
- **6.** Language-extension decisions.
- **7.** An `Err` module.
- **8.** Nested procedures.
- **9.** Close-out.

### Phase 12 — Detailed library/module support (voc's options, static/dynamic libraries, voc's module inventory)

**Goal**: decide, from primary sources and not from memory, what poc must
offer *beyond* what Phases 9-10 already give it - the command-line
surface a voc user expects, a way to build the libraries a program links
against, and which of the libraries and modules voc supplies are worth
having - and then build what the decisions call for. Phase 10 covers
exactly what poc's own source needs plus the Oakwood basic modules and
`SYSTEM`; this phase is everything else, and it starts as investigation:
steps 1-3 produce written inventories and decisions (recorded here and in
`AGENTS.md`), and only steps 4-6 write code. Placed before the VAX/VMS
backend (Phase 15) because the library question is an LLVM/Unix one and
nothing in the VAX work depends on it.

**Done** (closed 2026-10-02). The full account - design, every step, what
was found and decided along the way, testing - is in `doc/history/phases/phase-12.md`,
under the same step numbers:

- **1.** Which of voc's command-line options poc needs (`doc/developer/voc-options.md`).
- **2.** Building static and dynamic libraries with poc: 2a per-module code
  generation, 2b module keys, 2c `-library`, 2d `poc-rtl` built by `make`,
  2e using modules and libraries, 2f compiled modules without source
  (`-compile`), 2g `-lto`, 2h the fixtures.
- **3.** A complete inventory of the libraries and modules voc supplies
  (`doc/research/voc-module-inventory.md`).
- **4.** Deciding what poc supports: voc's runtime modules; its `src/library`
  waits for Phase 20.
- **5.** Implementing the runtime modules: 5a `Platform`, 5b `In.Name` and
  `VT100`, 5c finalization, 5d `Files`, 5e `Modules`, 5f `Reals`, 5g
  `Texts`, 5h `Oberon`.
- **6.** Exit gate.

### Phase 13 — Packaging, installation, and the User's and Reference Guides

**Inserted 2026-10-02 (user)**, before the VAX/VMS work: the phases after it
were renumbered, so the old Phases 13-18 are now 14-19. Records of closed
phases (`doc/history/phases/`, `doc/history/phase-11-inventory.md`, `doc/history/project-history.md`,
`doc/research/initializers-and-literals-survey.md`) keep the numbers they were
written with: there, "Phase 13" is today's Phase 14, and so on up to "Phase
18", today's 19. A second renumbering followed the same day, when record
and array literals became Phase 14 (user, 2026-10-02): the Phases 14-19
of that first renumbering are now 15-20, so a record written between the
two (`doc/history/phases/phase-12.md`) means today's 15-20 by its 14-19.

**Goal**: make poc something a person who did not build it can install
and use, on Linux and the three BSDs. That means an installed poc that
needs only clang and the C library (not voc, not the source tree), a way
to build it from source without voc, a release that can be downloaded, OS
packages, and the documentation to go with them: a User's Guide (how to
use poc), a Reference Guide (what exactly poc accepts and does), and a
`poc(1)` manual page. Placed before the VAX/VMS backend because it is
about the LLVM backend people can run today, and because writing the
guides is a review of the whole command line and runtime, best done
before a second backend adds to them.

**Done** (closed 2026-10-03): **Peaseblossom 0.1.0 is released** (tag
`v0.1.0`, a GitHub release with the tarball, its signature and the four
systems' packages). The full account - design, every step, what was found
and decided along the way, testing - is in `doc/history/phases/phase-13.md`, under
the same step numbers:

- **1.** Version and identity (`poc -version`, the library manifest's
  version).
- **2.** What a user has to work with: a walk-through, and its fixes
  (`poc <file>`, `-help`, `-c-flag`, error messages that name things).
- **3.** The installed layout and `make install` (`check-install`).
- **4.** The bootstrap seed: building poc without voc (`make seed`,
  `check-seed`).
- **5.** The release tarball (`make dist`, `distcheck`, `dist-sign`).
- **6.** The User's Guide (`doc/users-guide.md`, `doc/examples/`).
- **7.** The Reference Guide (`doc/reference-guide.md`) and `poc(1)`.
- **8.** OS packages (`packaging/`: Fedora, FreeBSD, OpenBSD, pkgsrc).
- **9.** Exit gate, and the 0.1.0 release.

### Phase 14 — Record and array literals, and structured constants

**Added 2026-10-02 (user)**, after Phase 13 and before the VAX/VMS work,
taking record and array literals out of the further extensions (now
Phase 19, where they were candidate 1, from Phase 11 A24). The later
phases moved up by one.

**Goal**: a value of a record or fixed array type written in an
expression, `Point{x := 1, y := 2}` and `Vector{1, 2, 3}`, in the LLVM
backend, with the front end's part shared by the VAX backend later.

**Done** (closed 2026-10-04): literals of named record and fixed array
types (record elements named; array elements positional or indexed,
`[48..57]: 1`), and structured constants, exported through the `.sym`
file. The rules are in `doc/developer/language-extensions.md`, "Record and array
literals"; the design and survey in `doc/developer/record-and-array-literals.md`;
the full account - decisions, every step, what was found, testing - in
`doc/history/phases/phase-14.md`, under the same step numbers:

- **1.** The rules settled in `doc/developer/language-extensions.md`.
- **2.** Front end: the literal node, parsing, checking.
- **3.** Structured constants: folding, selection, the `.sym` file.
- **4.** LLVM backend: entry-block stack slots, private constant globals.
- **5.** Documentation: the User's Guide and the Reference Guide.
- **6.** Exit gate (623ad98, 962c22a; rackhir passed both).

### Phase 15 — VAX/VMS MACRO-32 backend (scoped, deferred, non-executable)

**Goal**: `VaxTypes.Mod`, `VaxCodeGenerator.Mod` and a stub
`VaxToolchainDriver.Mod` emitting MACRO-32 for Phase 8's vertical slice,
each fixture's output reviewed by the user and assembled on the VAX/VMS
development system; linking and running are Phase 16's.

**Done** (closed 2026-10-08): `poc -emit-macro32` writes MACRO-32 for
the slice - integer, `CHAR`, `BOOLEAN` and `SET` values, fixed arrays
and base-less records, strings, the statements, ordinary procedures and
external `"VMS"` ones, the predeclared procedures that need no heap
(`INCL`, `EXCL`, `SHORT`, `LONG` and `ASH` added with the user
2026-10-08), traps, and programs of several modules with their start.
Each of the 35 `vax-` fixtures' `expected-vax.mar` was reviewed by the
user and is assembled on the development system, and 28 also link and
run under the VMS debugger (a widening of "done" decided with the
user). The design and every decision are in
`doc/developer/vax-macro32-backend.md`; the full account - every step,
what was found, the exit review, testing - is in
`doc/history/phases/phase-15.md`, under the design's step numbers:

- **1.** `VaxTypes.Mod`: sizes, offsets and the name scheme.
- **2.** `-emit-macro32`, a module's layout, `tools/vax-assemble`.
- **3.** Straight-line code.
- **4.** Control flow.
- **5.** Procedures and calls; external `"VMS"` procedures.
- **6.** Arrays, records and strings; debugger runs (`tools/vax-run`).
- **7.** The predeclared procedures; 7b, the slice widened.
- **8.** Several modules and the program's start.
- **9.** The phase record and the exit review.

### Phase 16 — Running on VAX/VMS: assemble, link, run, and bootstrap poc there

**Goal**: the MACRO-32 Phase 15 writes is assembled, linked and run on
VAX/VMS 5.5-2, with just enough runtime to compile poc itself, and poc -
built for VAX/VMS - then compiles its own source *on* VAX/VMS: the VMS
counterpart of Phase 10's fixed point.

**Done** (closed 2026-10-12): poc's output assembles, links and runs on
the SIMH VAX - 182 programs of the conformance suite build for the VAX
and print there what they print under the LLVM backend, or what a
reviewed `expected-vax-*` file says - with `rtl/vax`, the runtime poc
needs. poc built for VAX/VMS compiles itself there: V1's, V2's and V3's
31 `.mar` files are identical (`make vax-stages`), and 344 fixtures'
compilations under poc on the guest match the host's
(`make test-vax-guest-poc`). The design and every decision are in
`doc/developer/vax-macro32-backend.md`, sections 13-17; the full account
(every step, what was found, the exit review, what is left open) is in
`doc/history/phases/phase-16.md`:

- **1.** A working VAX/VMS environment and a way to drive it.
- **2.** Assemble, link and run hand-written, then generated, code.
- **3.** Widening the backend to what poc's own source uses.
- **4.** A minimal VAX runtime, `rtl/vax`.
- **5.** Test harness on VMS (`make test-vax`).
- **6.** Bootstrap on VAX/VMS: V1 = V2 = V3; the suite under poc there.
- **7.** The phase record and the exit review.

### Phase 17 — Detailed library/module support for VAX/VMS

**Goal**: for VAX/VMS, what Phase 12 did for the LLVM targets - libraries
poc can build and programs can link against, a decision about which
existing Oberon modules to support - and then what only VMS has: its own
native libraries, and asynchronous system traps.

**Done** (closed 2026-10-16): poc builds VAX libraries, each as an
object library and a shareable image under `-O2` and `-OC`: `POCRTL`,
all of `rtl/llvm`'s interfaces on VMS; `VMSDEF`, 243 modules generated
from `STARLETSD.TLB` by `tools/sdloberon`; and `VMSLIB`, twelve
hand-written modules over `LIB$`, `STR$`, `SOR$`, `CLI$` and the system
services, ASTs among them. A `["VMS"]` declaration passes each argument
as its formal says, an AST routine is an Oberon procedure, and the heap
runs with ASTs disabled. The kits, `POC-<version>.COM` and
`POC-VMS-<version>.COM`, install poc and its libraries on a VMS site.
The VAX fixtures went from 65 to 110, all passing on the guest, the AST
ones 20 times over. The design and every decision are in
`doc/developer/vax-macro32-backend.md`, sections 18-23, and
`doc/developer/vms-sdl-interfaces.md`; the full account (every step,
what was found, the exit review, what is left open) is in
`doc/history/phases/phase-17.md`:

- **1.** Static and dynamic libraries on VMS.
- **2.** Which existing Oberon modules to support on VMS.
- **3.** Implementing them on VMS: `POCRTL`.
- **4.** Which native VAX/VMS libraries to support.
- **5.** Calling native libraries from Oberon: the mechanisms,
  `VMSDEF`'s generator, `VMSLIB`, and fixtures of the supported tier.
- **6.** Asynchronous system traps.
- **7.** Distributing poc on VAX/VMS: the kits; the packages once `vax`
  is merged.
- **8.** Exit gate.

### Phase 18 — Direct VAX/VMS object files (no MACRO-32 in the loop)

**Goal**: `poc` writes VAX/VMS object modules (`.OBJ`) itself, so a
compile is Oberon source to object file and `LINK` is the only VMS tool
left in the build - the assembler (`MACRO`) drops out, and MACRO-32
stays as `-vax-macro32`, the readable form and the oracle.

**Done** (closed 2026-10-21, on the `vax-obj` branch): poc encodes
VAX instructions and writes VMS object modules itself
(`VaxInstructions`, `VaxEncoder`, `VaxObjectWriter`), each module's
image MACRO's byte for byte, for every VAX fixture and poc's own 42
modules. Every object has traceback records, and with `-g` the 5.5-2
debugger works by Oberon source line, variables and their types
included. Objects are poc's default on VMS (`-vax-objects`,
`-vax-macro32`); `-build`, `-compile` and `-library` take either, and
the VAX fixtures and `make test-vax` run both ways. poc rebuilds itself
on the guest from its own objects to a fixed point (V1 = V2 = V3 over
`.OBJ` files, `make vax-stages`), with `MACRO` run only for
`PocRtl.mar`; the kits stay MACRO-32. The VAX fixtures went from 110
to 116. The specification and every decision are in
`doc/developer/vax-object-language.md`; the full account (every step,
the exit review, what is left open) is in
`doc/history/phases/phase-18.md`:

- **1.** The object language, from the 5.5-2 documentation.
- **2.** An instruction-level representation under the code generator.
- **3.** The instruction encoder.
- **4.** The object writer, `VaxObjectWriter.Mod`.
- **5.** Debug and traceback information.
- **6.** Wiring it in: `-vax-objects` and `-vax-macro32`.
- **7.** Bootstrap again over objects, and the exit gate.

### Phase 19 — Further extensions to Oberon-2

**Goal**: settle the language extensions that are larger than Phase 11's -
each a design of its own, through the front end, the `.sym` format and both
backends - and implement the ones adopted. As in Phase 11, each starts with
a survey of what other Oberons do (and Modula-2/-3 where they are the only
precedent) and ends with the user's decision; "not adopted" is a legitimate
result, recorded in `doc/developer/language-extensions.md` like the others.

**Candidates** (from `000-todo.org`'s Extensions list and Phase 11's
inventory):

Record and array literals, candidate 1 here until 2026-10-02 (Phase 11
A24, moved here 2026-09-26), are Phase 14 now.

1. **Slices of one-dimensional arrays** (`000-todo.org`).
2. *voc's read-only parameters, `x-`*, were candidate 2 here until
   2026-10-05, when they were adopted and moved to "Ongoing language
   enhancements", to be done now.
3. **The terminator-based `ARRAY OF CHAR` assignment rule** (`000-todo.org`;
   decided against in Phase 11 A21, to reconsider).
4. **`QUOT(x, y)` and `REM(x, y)`**, truncated integer division and its
   remainder (the user, 2026-10-05): Ada's `/` and `rem`, C's `/` and `%`,
   beside the floor `DIV` and `MOD`, as predeclared function procedures
   rather than operators, so that no program's own `REM` breaks.
   `doc/developer/language-extensions.md`, "QUOT and REM", has the
   extension; its survey (`doc/research/truncating-division-survey.md`,
   done 2026-10-05) found no Oberon with it, ISO Modula-2's `/` and `REM`
   the one precedent, and Modula-3 with only the floor pair. **Adopted**
   by the user 2026-10-05, as `QUOT` and `REM`, the two together (`REM` is
   no use without `QUOT`), to be implemented at some point; not built
   yet.
5. **Unsigned integer types** (the user, 2026-10-06, after the FLTK
   binding declared C's unsigned types as the signed `SYSTEM.INT8` to
   `SYSTEM.INT64` of the same width, which pass the bits but compare,
   divide and widen as signed). Leaning, with the user: in SYSTEM, as
   `SYSTEM.UINT8`, `UINT16`, `UINT32` and `UINT64`, beside the signed
   fixed-width types already there for C, and outside the inclusion
   chain `SHORTINT ⊆ INTEGER ⊆ LONGINT ⊆ HUGEINT`, which they do not fit
   (`UINT32` is not within `INT32`, and no signed type holds `UINT64`).
   To settle: which mixtures with signed types are allowed without a
   conversion (only those that lose no value, such as `UINT8` to
   `INTEGER`?) and which conversions are written how; arithmetic modulo
   2^n, with unsigned comparison, `DIV` and `MOD` (LLVM's `udiv`,
   `urem`, `icmp ult`; the VAX's unsigned branches); `UINT64`'s
   constants above `MAX(HUGEINT)`, its `MAX` and `MIN`, and printing it
   (`Out`, `OutStr`); and `-strict`. Wrapping means on overflow and
   underflow both (the user, 2026-10-08). The survey,
   `doc/research/unsigned-survey.md` (done 2026-10-08), found two
   placements with precedent: a family of their own, apart from the
   signed types (the Oakwood Guidelines' recommendation, XDS's
   `SYSTEM.CARD8` to `CARD32`, GNU Modula-2's expression rule), and
   Active Oberon's single chain, in which a signed value goes into an
   unsigned type of its size without a conversion. Oberon-07 and Oberon+
   have only an unsigned `BYTE`, Component Pascal none, and Modula-3 and
   Oberon System 3's `BIT` give unsigned operations on signed types as
   procedures. **Adopted** by the user 2026-10-08:
   `doc/developer/language-extensions.md`, "Unsigned integer types", has
   the extension - `SYSTEM.CARD8`, `CARD16`, `CARD32` and `CARD64`, a
   family apart from the signed integers and included in the reals;
   `SYSTEM.VAL` the only conversion between the families, `SHORT` and
   `LONG` within it; unary minus allowed; values above `MAX(HUGEINT)`
   as hexadecimal patterns, not decimal literals; `FOR` counting down by
   subtraction. With it, every `FOR`, signed ones included, ends before
   a step that would pass its final value (`language-extensions.md`,
   "FOR final value"), so that a CARD counted down to 0, or any loop up
   to `MAX(T)`, ends. `SYSTEM.ADDRESS` stays signed (decided the same
   day; "Open design questions", below). With it, **`SYSTEM.CARD`**
   (decided with the user the same day): an unsigned type as wide as
   `ADDRESS` (the machine word, on every target poc has), for C's
   `size_t` and `uintptr_t`, unsigned address comparisons (the
   collector's `MIN(SYSTEM.ADDRESS)` bias) and VAX system-space
   addresses, which start at 80000000H. A type of its own, as `ADDRESS`
   is, not an alias of `CARD32` or `CARD64`, so that a program passing it
   as a `VAR` parameter does not compile on one width and fail on the
   other; it and the `CARDn` of its width include each other, and it is
   otherwise a member of the CARD family (`SYSTEM.VAL` to and from
   `ADDRESS`). No signed counterpart: `ADDRESS` is the signed word-sized
   type, under that name only (the user). **Implemented 2026-10-14** for
   the LLVM backend, with the new end of every `FOR` loop and the text
   procedures `Card` and `CardHex` (`Out`, `Err`, `OutStr`) and `Card`
   (`In`, `InStr`), named with the user that day; what was settled while
   building it, and the fixtures, are in `language-extensions.md`,
   "Unsigned integer types". The VAX backend's part follows on the `vax`
   branch (Phase 17). **Done for the VAX on 2026-10-14**, on the `vax`
   branch. That includes the new `FOR` end, the runtime's `Card`
   procedures, and `POC_CDIV`, `POC_CMOD` and `POC_CTOG`. The record is
   `vax-macro32-backend.md` section 20; `sdloberon`'s `CARDn` follows.
6. **Arrays whose lengths are run-time values** (the user's question,
   2026-10-27): `VAR buf: ARRAY n OF CHAR` with `n` not a constant, for
   local variables (perhaps unexported module variables), never for
   types, fields or element types. Analysed in
   `doc/research/runtime-length-arrays.md`: storage made on entry as an
   open-array value parameter's copy is now, lengths evaluated once in
   declaration order under A23's rules, typed as an open array, a length
   that is not positive trapping with exit 7, not an assignment target
   at first; the risk is stack exhaustion. **Undecided**; the survey of
   other languages (the Oberons, Algol, Ada, C99, Modula-2 and -3) is
   still to do, as that file's section 8.
7. **Concurrency** (the user's question, 2026-11-13): threads,
   coroutines or nothing. Surveyed in
   `doc/research/concurrency-survey.md` (the Oberons, Modula-2 and -3,
   Ada, Go; pthreads probed on atla, DECthreads on the SIMH VAX). Its
   Proposal's item 1 was **adopted and documented 2026-11-13**: a program
   has one thread, and a signal handler only sets the program's own
   variables, which the main line reads by `SYSTEM.GET` (a plain read in
   a loop was hoisted at `-opt 1` and up, and the loop never ended).
   `language-extensions.md`, "Threads and signal handlers". Documentation
   only: nothing checks either rule. Item 2, an Oakwood `Coroutines`
   module (option B), was **adopted 2026-11-13** and implemented on both
   back ends the same day (`doc/developer/coroutines.md`; "Ongoing
   library enhancements", 4; `language-extensions.md`, "Coroutines").
   Item 3, a cooperative tasks library over it (option C), was
   **adopted 2026-11-14** and implemented on both back ends the same
   day (`doc/developer/tasks.md`; "Ongoing library enhancements", 5;
   `language-extensions.md`, "Tasks"). **Undecided**: a heap re-entry
   trap on LLVM like the VAX's trap 15.
8. **Concatenation operators `++` and `+++`** (`000-todo.org`; added
   2026-12-03): `++` concatenates strings (arrays of characters), each
   piece stopping at its 0X; `+++` concatenates arrays, always copying
   each whole, arrays of characters included. To decide: where the result
   lives (a value of what length, and whether it may be assigned only to a
   variable long enough, or passed as an open-array value parameter), how
   it meets the array assignment rule and candidate 3 (which also decides
   whether a character array's 0X matters), and constant folding of
   string constants. Undecided; a survey of other dialects (Active
   Oberon, Oberon+, Component Pascal's `+` on strings, Modula-2 and -3)
   comes first.

**Exit gate**: every candidate has a recorded decision; each adopted one has
fixtures, is rejected by `-strict`, and passes `make check` on Linux and the
three BSDs (and, once Phase 16 exists, on VAX/VMS).

### Phase 20 — voc's library modules

**Goal**: decide which of the modules under voc's `src/library` poc
offers, and build those. Moved here from Phase 12 step 4 (user,
2026-09-27): Phase 12 makes poc compatible with voc's runtime modules
only, and the libraries wait until everything else is done.

**Starting point**: Phase 12 step 3's inventory,
`doc/research/voc-module-inventory.md` (regenerated by `tools/voc-inventory/
inventory`, since Phase 12's runtime work changes what poc accepts),
with its findings: most of the library reaches voc's `Platform`; ten
modules hold voc's inline C; s3's zlib is Oberon, not C; only `oocX11`
needs an outside C library (Xlib); the families overlap heavily
(strings, random numbers, real conversion, sets); several modules are
written for one machine (`ulmMC68881`, `ulmSys`); the licences differ
(LGPL for OOC and Ulm, the ETH Oberon licence for s3, whose text is
still to be fetched, none for `powStrings` and `Listen`).

**Steps**: sort every module into wanted (with a priority), deferred or
not wanted, with the reason. Criteria: how useful it is to a program
written against voc; whether it can be written for all four Unix-likes;
whether it needs an outside C library; how much of it is the host
Oberon *system*; its licence; and the cost. Then implement the wanted
ones into a library of their own, with fixtures compared with voc, and
the same exit gate as Phase 12 step 6.

## Releases

The records of the releases since 0.6.0 - what each held and how it was
made, as `doc/developer/DEVELOPER.md` section 7 says - are in
`doc/history/releases.md`, and a new release's record goes there.
Those of 0.1.0 to 0.5.0 are in their phases' records:
`doc/history/phases/phase-13.md` (0.1.0), `phase-14.md` (0.2.0) and
`phase-15.md` (0.3.0 to 0.5.0).

- 0.6.0, 2026-10-14
- 0.7.0, 2026-10-17
- 0.8.0, 2026-10-21
- 0.9.0, 2026-10-24
- 0.10.0, 2026-10-28
- 0.10.1, 2026-10-28
- 0.11.0, 2026-11-02
- 0.11.1, 2026-11-06
- 0.11.2, 2026-11-07
- 0.12.0, 2026-11-15
- 0.13.0, 2026-11-15
- 0.13.1, 2026-11-16
- 0.14.0, 2026-11-16
- 0.15.0, 2026-11-20
- 0.16.0, 2026-12-02
- 0.17.0, 2026-12-03

## Ongoing bug fixing

Bugs found outside a phase's own work - by using poc on other programs -
fixed as they come, alongside whichever phase is current. Each item says
where it was found, and is marked `[fixed]` once its fix, with a
fixture, is committed (`git log -S` on the item finds the commit). A
fixed item then moves to `doc/history/ongoing-work.md`, leaving here a
line with its number and title, so that numbers are not reused and a
reference such as "bug 37" still leads to it.

The four found porting olibfyaml to poc (`~/Repos/Oberon/polibfyaml`),
fixed in 526d7ba, are in `doc/history/phases/phase-14.md`.

Those fixed while Phase 15 was current, 1-6, are in
`doc/history/phases/phase-15.md`.

Those fixed while Phase 16 was current, 7, are in
`doc/history/phases/phase-16.md`.

Those fixed while Phase 18 was current, 8-10, are in
`doc/history/phases/phase-18.md`.

11. On the VAX, a program whose main module calls no `NEW` got no
    collector setup, even when a library module it uses allocates
    [fixed]: `doc/history/ongoing-work.md`.

12. An import of a file that declares another module got a false error
    [fixed]: `doc/history/ongoing-work.md`.

13. That failure left a `.sym` behind [fixed]:
    `doc/history/ongoing-work.md`.

14. Two tracked files differed only in case, so the repository would not
    check out on a case-insensitive file system [fixed]:
    `doc/history/ongoing-work.md`.

15. A function procedure can be called as a statement [fixed]:
    `doc/history/ongoing-work.md`.

16. An error found while writing a `.sym` leaves the file behind, and
    the compile carries on [fixed]: `doc/history/ongoing-work.md`.

17. `-compile` calls the file it was given an imported module [fixed]:
    `doc/history/ongoing-work.md`.

18. A string literal in an array index is never emitted [fixed]:
    `doc/history/ongoing-work.md`.

19. `vax-coroutines-asts` depends on how fast the guest runs [fixed]:
    `doc/history/ongoing-work.md`.

20. TaskInput takes a failed mailbox read for the end of the input
    [fixed]: `doc/history/ongoing-work.md`.

21. valgrind's memcheck can't follow a program's coroutines [fixed]:
    `doc/history/ongoing-work.md`.

22. Tasks' deadlines on VAX/VMS move when the clock is set [fixed]:
    `doc/history/ongoing-work.md`.

23. TaskInput on POSIX takes a read that EINTR interrupts for the end of
    the input [fixed]: `doc/history/ongoing-work.md`.

24. `Platform.GetClock`'s first call overruns a small task stack on
    NetBSD amd64 and OpenBSD i386 [fixed]:
    `doc/history/ongoing-work.md`.

25. `In.Int`, `In.LongInt`, `InStr.Int` and `InStr.LongInt` truncate a
    number too large for their variable and still set `Done` [fixed]:
    `doc/history/ongoing-work.md`.

26. `Files` on 32-bit targets truncates a seek position of 2^32 or more,
    so it seeks to the wrong place [fixed]:
    `doc/history/ongoing-work.md`.

27. `MAX(SYSTEM.ADDRESS)` and `MIN(SYSTEM.ADDRESS)` are refused [fixed]:
    `doc/history/ongoing-work.md`.

28. The collector frees an object of a record with no fields while it is
    still reachable, on 64-bit targets [fixed]:
    `doc/history/ongoing-work.md`.

29. `tools/bench/gc-compare.sh`'s poc-ir workload stops at once [fixed]:
    `doc/history/ongoing-work.md`.

30. Three stray tokens before `MODULE` crash poc with a NIL pointer
    dereference [fixed]: `doc/history/ongoing-work.md`.

31. The VAX back end refuses a structured constant indexed with a
    variable [fixed]: `doc/history/ongoing-work.md`.

32. The LLVM back end does not fold a selector on a structured constant
    in a statement [fixed]: `doc/history/ongoing-work.md`.

33. `vax-asts-heap` can count too few collections [fixed]:
    `doc/history/ongoing-work.md`.

34. A module that declares `GarbageCollectedHeap.Allocate` as an
    external and also allocates gets it declared twice in its `.ll`
    [fixed]: `doc/history/ongoing-work.md`.

35. On VAX/VMS, a fault or `LIB$STOP` loses the line Out is keeping
    when the program has written nothing to SYS$OUTPUT yet [fixed]:
    `doc/history/ongoing-work.md`.

36. `llvm-gc-collect` traps 11 on arm64 [fixed]:
    `doc/history/ongoing-work.md`.

37. Fixtures write, or look for, files that differ only in case [fixed]:
    `doc/history/ongoing-work.md`.

38. An import cycle among source modules is reported as an unknown
    module [fixed]: `doc/history/ongoing-work.md`.

39. `-build` ignores a file after the program's file that it does not
    take [fixed]: `doc/history/ongoing-work.md`.

40. On VAX/VMS, after a warning's or an error's traceback, every line Out
    writes is lost when SYS$OUTPUT is a file it had not opened yet
    [fixed]: `doc/history/ongoing-work.md`.

41. The VAX backend refuses an `&` or `OR` value nested a few deep,
    which a condition takes [fixed]: `doc/history/ongoing-work.md`.

42. The fixture `llvm-platform-files` fails now and then on cymoril
    (OpenBSD i386) with "poc and voc disagree under -O2": on 2026-10-02
    (Phase 12 step 5c, then put down to a killed run's leftover
    `test.sh`) and on 2026-12-06 in item 21's gate for candidate 4, a
    VAX-only change, after which three reruns of the fixture alone
    passed. The fixture keeps neither program's output, so what differed
    is not known; it should keep `voc-O2-output` and `poc-output` on a
    disagreement, and the next failure then shows which check.

43. On VAX/VMS, `rtl/vax/GarbageCollectedHeap.Mod` made a program
    fails in the encoder [fixed]: `doc/history/ongoing-work.md`.

44. `poc -strict -compile` and `poc -strict -library` accept an extension
    the checker finds [fixed]: `doc/history/ongoing-work.md`.

45. `poc -opt 2 -compile` of a module body that calls many procedures
    became ten times slower with item 21's candidate I [fixed]:
    `doc/history/ongoing-work.md`.

46. `make vax-kit` fails in a checkout whose path has a `.` in it
    [fixed]: `doc/history/ongoing-work.md`.

## Ongoing library enhancements

Additions to the runtime library (`rtl/llvm`) that using poc on other
programs shows are wanted, made as they come, alongside whichever phase
is current. Each item says where the need was found, and is marked
`[done]` once it is committed with its fixtures, its `rtl/llvm/README.md`
entry and the Reference Guide regenerated (`tools/rtl-reference
update`). A done item then moves to `doc/history/ongoing-work.md`,
leaving here a line with its number and title.

Those done while Phase 15 was current, 1 and 2, are in
`doc/history/phases/phase-15.md`.

3.  `OutStr`'s procedures that append at a position kept by the caller
    (`VAR pos`) [done]: `doc/history/ongoing-work.md`.

4.  An Oakwood `Coroutines` module on both back ends [done]:
    `doc/history/ongoing-work.md`.

5.  A `Tasks` module on both back ends [done]:
    `doc/history/ongoing-work.md`.

6.  Timed descriptor waits in `Tasks` [done]:
    `doc/history/ongoing-work.md`.

7.  System services beyond voc's `Platform` [done]:
    `doc/history/ongoing-work.md`.

8.  `In.Peek` [done]: `doc/history/ongoing-work.md`.

9.  Listing a directory's files in `Directories`, on Unix as on VMS.
    Found while making `poc -show-module` match a module's name ignoring
    case ("Ongoing implementation enhancements" 19, 2026-12-03): Files
    cannot read a directory, and `Directories.NextFile` finds files by
    pattern only on VMS (`LIB$FIND_FILE`, `rtl/vax`); on Unix it returns
    the pattern itself. So poc lists directories through the shell:
    `Poc.ModuleNameIgnoringCase` (`ls -1` of the library, interface,
    current and import-path directories, when no file is spelt as given)
    and `Libraries.OtherTargets` (`*/<model>/<M>.owner`), each with
    `Platform.System` and a scratch file in `/tmp`, skipping a directory
    whose name has a single quote. Wanted: `NextFile` (or a procedure
    beside it) giving each entry of a directory in turn on the LLVM back
    end, from `opendir`/`readdir` in `Directories.c`, on Linux and the
    three BSDs; and the same in `rtl/voc/Directories.Mod`, Stage 0's
    twin, since poc's own source would call it. Then both shell uses go,
    with their fork, scratch file and quoting limit. Kept as the shell
    for now (the user, 2026-12-03): `-show-module`'s is a rare fallback.

## Ongoing language enhancements

Language extensions that using poc on other programs shows are wanted,
made as they come, alongside whichever phase is current, rather than
waiting for Phase 19. Each is decided with the user and written up in
`doc/developer/language-extensions.md` first. An item is marked `[done]` once it is
committed with its fixtures, `-strict` rejects it, `make check` passes on
Linux and the three BSDs, and the User's and Reference Guides say what it
is. A done item then moves to `doc/history/ongoing-work.md`, leaving
here a line with its number and title.

Those done while Phase 15 was current, 1 and 2, are in
`doc/history/phases/phase-15.md`.

Those done while Phase 17 was current, 3, are in
`doc/history/phases/phase-17.md`.

4.  External variables [done]: `doc/history/ongoing-work.md`.

5.  Predeclared unsigned types [done]: `doc/history/ongoing-work.md`.

6.  Indexing a string constant [done]: `doc/history/ongoing-work.md`.

7.  `["INLINE"]` and `["NOINLINE"]` on a procedure (possible; raised by
    the user 2026-12-08, after bug 45, not yet decided): `PROCEDURE
    ["INLINE"] P(...); ... END P;`, a procedure with a body, asking that
    calls of it be inlined, or never be. Estimated with the user:
    - **Front end, small.** `[...]` after `PROCEDURE` now always means an
      external procedure with no body (`Parser.ParseProcedureInDeclSeq`);
      it would take `"INLINE"`/`"NOINLINE"` and parse the body, the flag
      kept on `ProcDeclNode` and the procedure's object beside
      `externalConvention`. Errors: either on an external or one that a
      forward declaration disagrees with, both on one procedure, and
      either under `-strict`. No `.sym` change: the attribute matters
      only where the body is compiled.
    - **LLVM, small.** One attribute on the `define`: `alwaysinline` (or
      `inlinehint`) and `noinline`; LLVM does the rest, and under `-lto`
      across modules too. To check: whether `alwaysinline` beats the
      call-site `noinline` bug 45 puts on a module body's run-once calls
      (so an explicit `INLINE` would win).
    - **VAX, trivial or large.** The back end has no inliner: accepting
      both and ignoring `INLINE` is trivial (`NOINLINE` already holds);
      a real inliner (parameters substituted, the callee's locals in the
      caller's frame, `RETURN` in an expression, traceback and `-g` line
      records kept right) is large.
    To decide: force (`alwaysinline`, where a recursive procedure cannot
    be wholly inlined) or hint (`inlinehint`, nearly invisible at `-opt
    2`); within a module only, across modules only with `-lto` (inlining
    an imported body without it means writing bodies to `.sym` and poc
    inlining them itself, large); the VAX ignoring `INLINE`; allowed on a
    type-bound procedure, affecting only calls LLVM can resolve to it.
    Suggested: `alwaysinline`, within a module or with `-lto`, ignored on
    the VAX, allowed on type-bound procedures; documented in
    `doc/developer/language-extensions.md` and the guides, with an IR
    fixture and rejection fixtures. Other Oberons spell such marks
    differently (Active Oberon's `{...}`, voc's `PROCEDURE -Name` for C
    macros); the brackets match `["C"]` and `["VMS"]`.

## Ongoing implementation enhancements

Changes to how poc builds, links and packages programs and libraries that
using poc on other programs shows are wanted, made as they come,
alongside whichever phase is current. Each item says where the need was
found and what was decided with the user, and is marked `[done]` once it
is committed with its fixtures, `make check` passes on Linux and the
three BSDs, and the User's and Reference Guides and poc(1) say what it
does. A done item then moves to `doc/history/ongoing-work.md`, leaving
here a line with its number and title. Made on `main` (and, for the VAX,
on the `vax` branch until it was merged into `main`, 2026-10-17).

Those done while Phase 15 was current, 1-4, are in
`doc/history/phases/phase-15.md`.

Those done while Phase 18 was current, 5-7, are in
`doc/history/phases/phase-18.md`.

8.  poc on VAX/VMS needs less memory and a smaller working set [done]:
    `doc/history/ongoing-work.md`.

9.  Linking what poc did not compile [done]:
    `doc/history/ongoing-work.md`.

10. Libraries without a shared object [done]:
    `doc/history/ongoing-work.md`.

11. A VMS site rebuilds poc through the object back end [done]:
    `doc/history/ongoing-work.md`.

12. The examples as source, for a VMS site with poc installed [done]:
    `doc/history/ongoing-work.md`.

13. Investigate: the collector turning off valgrind's error reporting
    while it collects [done]: `doc/history/ongoing-work.md`.

14. Structured constants re-exported, and the copies of them each module
    makes [not to be done until a program shows the cost] (the user,
    2026-11-19; a test of re-exporting, M3 exporting
    `origin* = Point{...}` and `identity* = Matrix{{1, 0}, {0, 1}}`, M2
    re-exporting them as `origin* = M3.origin`, M1 printing
    `M2.origin.x` and `M2.identity[1,1]`). It works, and the constants
    have no storage of their own, by design
    (`doc/developer/record-and-array-literals.md`, "In memory"): neither
    M3.o nor M2.o defines a symbol for them, M2.sym carries the value
    folded to its literal, `origin* = M3.Point{x := 0, y := 0}`, not a
    reference to M3's, and M1 makes its own `@M1.-const.<n>`, a private
    constant global. A re-export is an alias of the value, not of a
    location; as a constant has no address, nothing can tell. What the
    test showed could be better:
    - **A selector with constant operands is not folded in a statement.**
      `M2.origin.x` and `M2.identity[1,1]` load from M1's copy, with a
      run-time index check on constants. It is a bug, not the
      re-export's, and not only an imported constant's: "Ongoing bug
      fixing", 32.
    - **One module can hold two copies of one constant.**
      `StructuredConstGlobal` (`src/back/llvm/LLVMCodeGenerator.Mod`)
      shares a global by the `Types.Value` it holds, and `M3.origin` and
      `M2.origin` are two values read from two .sym files, so a module
      using both gets `@M5.-const.1` and `-const.2`, equal. Share them by
      type and contents instead. (`unnamed_addr` lets LLVM merge them
      when optimizing; this is about `-O0` and the VAX.)
    - **To decide with the user: one copy for the program.** Each
      importer that needs memory still has its own. A shared one would
      be a `linkonce_odr` global with a name from the exporting module
      and the constant (`@M3.origin`, kept in a comdat), which a
      re-exporter's .sym would have to name back to M3; or the exporter
      would define it, and an importer would then link to it, as now it
      does not. Small constants likely do not repay that; a large table
      used in many modules might. Either way the .sym keeps the value,
      so the compiler folds what it can as now; the shared global is only
      the copy in memory, for passing the constant or indexing it with a
      variable.
    - **Not to be done until a program shows the cost** (the user,
      2026-11-19). Once bug 32 is fixed, a copy is made only for a
      constant passed, selected whole or indexed with a variable;
      `unnamed_addr` lets LLVM merge equal copies when optimizing, and
      across modules under `-lto`; and one copy for the program would
      tie a re-exporter's .sym to the exporter's and need its own design
      on the VAX, whose object language has no comdat. Bug 32 is fixed
      on its own, under "Ongoing bug fixing".

15. A `NEW` the heap cannot satisfy always traps, with hooks [done]:
    `doc/history/ongoing-work.md`.

16. The collector thrashes at the heap ceiling [done]:
    `doc/history/ongoing-work.md`.

17. A VMS message file for poc's traps (the user, 2026-11-20; from item
    15). Decided in outline, and its open points on 2026-12-01;
    checked on VMS by a probe the same day; nothing is started. The
    build plan, what changes where and in which order, is
    `doc/developer/vms-trap-messages.md`.
    - **The need.** On VMS a poc trap writes its message and `$EXIT`s
      with `%X10000000 + 8*c + 2`: facility 0 (`SYSTEM`), message
      number *c*, severity error, DCL's message suppressed (bit 28).
      Facility 0 is VMS's own, so `$GETMSG`, `Conditions.Message` and
      `HELP/MESSAGE` give a system message, or none, for *c*, not
      poc's; and a trap that signals (item 15's out-of-memory trap,
      `LIB$STOP`) has no message of poc's to print.
    - **The proposal.** A message source, `POCMSG.MSG`, gives every
      trap a message in a facility of poc's own, `POC`, with *c* kept
      as the message number:
      ```
              .TITLE      POCMSG  poc run-time traps
              .FACILITY   POC, <number> /PREFIX=POC$_
              .SEVERITY   ERROR
              .BASE       2
      INDEX   <index out of range>
      NOCASE  <no matching CASE label>
      NILREF  <NIL pointer dereference>
      ...
      HEAPEXH <heap exhausted: NEW cannot allocate the block>
      ...
      HOOKFULL <AddOutOfMemoryHook: the table of hooks is full>
              .END
      ```
      The names are placeholders; the texts are reference-guide.md's
      trap table's. The condition value is then: severity in bits 0-2
      (error, or fatal after `LIB$STOP`); *c* in bits 3-14; bit 15, the
      facility-specific bit, and bit 27, customer-defined, both set by
      `MESSAGE`; poc's facility number in bits 16-26; bit 28 set as now
      for a trap that `$EXIT`s, so DCL does not repeat poc's message.
    - **Where it is built.** poc's VMS runtime is always built on VMS:
      `@BUILD` runs `POCRTL_BUILD.COM`, which assembles the modules'
      `.MAR` and makes `POCRTL.OLB` and `POCRTL.EXE`
      (vax-vms-guide.md's table of the kit). It would run `MESSAGE` on
      `POCMSG.MSG` and put the object in both, cross-compiled programs
      (`-vax-objects`) included. The trap code refers to the message
      symbols (`POC$_HEAPEXH`), so `LINK` takes the module in by itself.
    - **What it gives.** Every trap's status has poc's message:
      `$GETMSG`, `Conditions.Message`, `SET MESSAGE`. Item 15's
      out-of-memory trap `LIB$STOP`s with `POC$_HEAPEXH`, and VMS prints
      "%POC-F-HEAPEXH, ..." and its traceback. Other traps could later
      signal too, for their tracebacks; not part of this item.
    - **What changes.** The statuses: a DCL procedure's
      `($STATUS .AND. %XFFF8) / 8` (reference-guide.md) gives *c* + 4096
      with bit 15 set, and becomes `.AND. %X7FF8`; reference-guide.md,
      vax-vms-guide.md and the VAX tests that check statuses change with
      it. A release-note item.
    - **Decided with the user (2026-12-01).**
      - The facility number is 1292 (`%X50C`), one constant in poc's
        source and in `POCMSG.MSG`. A trap's status is then
        `%X1D0C8000 + 8*c + 2` (trap 4: `%X1D0C8022`).
      - `HALT(c)`, *c* from 1 to 255, moves to `POC` as message number
        256 + *c*, with no message behind it, so traps (2-21) and halts
        no longer share numbers; `$GETMSG` gives `%NONAME-E-NOMSG` for a
        halt. A DCL procedure takes `($STATUS .AND. %X7FF8) / 8`: below
        256 a trap, else a halt of that less 256. `HALT(0)` stays
        `SS$_NORMAL`; `Files`' 99 and `Modules.Halt` go as `HALT`.
      - The names, as `POC$_<name>`: 2 `INDEX`, 3 `NOCASE`, 4 `NILREF`,
        5 `GUARD`, 6 `NOWITH`, 7 `BADLEN`, 8 `ENTIER`, 9 `ARRSHORT`,
        10 `ASSERT`, 11 `HEAPEXH`, 12 `NORETURN`, 13 `DYNTYPE`, 14
        `RANGE` (one text for `SHORT`, `CHR` and `VAL`), 15 `ASTNEW`, 16
        `COBODYRET`, 17 `COMISUSE`, 18 `CONOSTACK`, 19 `DEADLOCK`, 20
        `TASKMISUSE`, 21 `HOOKFULL`; the texts are the trap table's,
        `ASSERT`'s without its *n*, and `RANGE`'s "SHORT, CHR or VAL
        argument out of range".
      - `-trap-location`'s text: poc keeps writing its own line to
        `SYS$ERROR` first, unchanged (as on LLVM, so the fixtures still
        compare the two back ends), and `$EXIT`s with bit 28 set as now;
        the messages are fixed text with no FAO argument, serving only a
        look-up of the status (`F$MESSAGE($STATUS)`, `$GETMSG`,
        `Conditions.Message`). The traps with several texts get one
        message each, generic for 17 ("misuse of Coroutines") and 20
        ("misuse of Tasks"); poc's own line still names the case. Trap
        11, which signals, prints poc's line, then VMS's
        `%POC-F-HEAPEXH` and its traceback. Not chosen: signalling every
        trap with the location as an `!AS` argument, which would change
        the VAX's text from LLVM's and every VAX trap fixture's expected
        output.
    - **Checked on VMS (2026-12-01, a probe on the SIMH guest;
      `vms-trap-messages.md` section 8).** `MESSAGE` sets bits 15 and 27
      and `.BASE 2` gives the numbers wanted (`POC$_NILREF` is
      `%X0D0C8022`). `$GETMSG` and `$PUTMSG` find the messages in a
      running program linked from an object library and from a
      shareable image alike, bit 28 or not, so the object library route
      is enough. `LIB$STOP(POC$_HEAPEXH)` prints `%POC-F-HEAPEXH`, fatal
      though declared an error, so `HEAPEXH` is declared `/FATAL`. After
      the program exits, DCL's `F$MESSAGE($STATUS)` finds no message
      unless a message image is loaded, so the kit also builds
      `POCMSG.EXE` and `SETUP.COM` runs `SET MESSAGE` on it.

18. `-verbose` shows the files poc reads and writes [done]:
    `doc/history/ongoing-work.md`.

19. `poc -show-module`, as voc's `showdef` [done]:
    `doc/history/ongoing-work.md`.

20. Rebuilding by content, as Go does (`000-todo.org`; added
    2026-12-03). Go hashes a package's source, the compiler's flags and
    version, and its imports' hashes, and looks the result up in a build
    cache, with no use of file times. poc already reuses an object
    that way (0.5.0; reference-guide.md, "Objects reused": a hash of the
    `clang -c` command and the IR, and for a C part of every file it
    read), but it runs the front end and writes the IR on every build,
    and its objects sit in the output directory, not a cache shared by
    every build. To investigate: what a build of poc itself or of a
    larger program would save by skipping the front end for a module
    whose source, options, poc version and imports' keys hash the same
    (its `.sym` and `.ll` kept); and whether a shared cache is worth its
    cleaning. Not started.

21. Compiling faster, most of all on VAX/VMS (added 2026-12-05, from
    `doc/developer/performance-comparisons.md`). On the SIMH guest poc
    compiles the 400-function program of `tools/compile-speed` in 96 s
    of CPU, 9-25× DEC's compilers, and "hello" in 3.7 s against DEC
    Ada's 0.1 s. Timed stage by stage there (`-check-syntax`, `-check`,
    `-emit-vax-object`): parsing 6.9 s, checking 4.9 s, code and object
    84 s; for hello, checking 1.0 s (reading `Out`'s interfaces) and
    code and object another 2.7 s, against 0.1 s for an empty module.
    The same VAX compile on atla (`-target vax-dec-vms`) takes 0.11 s,
    900× less, where ordinary code runs only about 300× faster there: poc
    as a VAX program is about 3× slower than the machine explains, in
    every stage. In order:
    1. **Read each imported interface once per run.** Compiling hello
       opens about 150 files on atla: `Out.sym` 6 times, `RealDigits.sym`
       12, the `.owner` files 10-16 times each, since the driver's steps
       (`Poc.Mod`'s many `ReadSource`/`ReadModuleSource` calls) each read
       and parse an import again. Keep each interface's text, and each
       owner found, for the rest of the run. Expected: hello on the guest
       from 3.7 s to about 1 s.
    2. **Hash a scope's names in `SymbolTable`.** `Find` and `FindLocal`
       search a list, and the checker and both code generators look a
       name up again at every use, so the time grows with uses ×
       declarations: on atla `Find`/`FindLocal` are 7% of a VAX compile
       at 400 procedures, 59% at 1,000 and 84% at 4,000. Names are
       interned, so a table keyed by the name's pointer, made once a scope
       has more than a few names, is local to `SymbolTable`.
    3. **Profile on the guest.** The rest of atla's profile at 400
       procedures is spread out (the collector about 30%, the lexer
       about 12%, reading files about 15%), and on the guest those run as
       poc's own VAX code with VMS's heap settings. DEC's PCA, if the
       guest has it; else a `$SETIMR` sampler of the PC in poc's runtime,
       switched on by a logical name. Add the stage timings to
       `tools/compile-speed` (`vax-bench.sh phases`).
    4. **Better VAX code from `VaxCodeGenerator`.** It keeps every
       variable in memory and uses R0-R5 only within one expression;
       poc's benchmark program runs 2.1× slower than VAX C's on the
       guest, and poc is itself such a program. Keeping a procedure's
       most-used locals in R6-R11 first. Needs a design first; speeds up
       every program poc builds for the VAX too.
    5. Then, as the profile says: the collector's growth and starting
       size on VMS, and `-vax-macro32`'s memory (133 s and 63,072 pages
       against the object path's 95 s and 26,570 for the 400-function
       program).

    Steps 1 and 2 done 2026-12-05 on the `compile-speed` branch, measured
    on atla with `-target vax-dec-vms -emit-vax-object`, objects unchanged
    byte for byte:
    - Step 1: `SemanticActions` keeps each interface read from a library
      and checked without an error for the rest of the run
      (`FindLibraryInterface`, `NoteLibraryInterface`; the driver's
      `DiscoverLibraryModule` uses it too), and `Libraries.ReadOwner`
      each `.owner` file it read (forgotten when poc writes, deletes or
      copies one). The cause was not the driver's steps but each
      library module's check starting a fresh cache, so re-reading its
      whole import closure. Hello opens 97 files, not 191: 11 `.sym`
      files, not 47, and 20 `.owner` files, not 78.
    - Step 2: a scope of more than 16 names gets chains by
      `Names.Hash` of the name's text (a pointer has no hash in strict
      Oberon), doubled as it grows. And `VaxEncoder`'s label table, fixed
      at 1,021 chains, now doubles too: at 4,000 procedures its chains
      had grown long. 1,000 procedures: 0.36 s to 0.16 s; 4,000: 6.0 s
      to 0.77 s, memory the same. The collector is now about half of
      the profile.

    On the guest (2026-12-05, `tools/compile-speed`'s programs, the
    branch's V1 from `vax-stages -to v1 -install` against the installed
    0.17.0, CPU seconds, median of three): hello 3.61 to 1.24; 400
    functions 97.2 to 104.0 (+7% in all three runs; part may be the
    build, since 0.17.0 is the release's image); 1,000 functions 279.7
    to 269.6 (one run). Page faults about 10% fewer for the two big
    programs. So step 1 works on VMS, and step 2 does nothing there:
    the big programs' time is elsewhere. The guest has no PCA (no
    `PCA*` file in `SYS$SYSTEM`, `SYS$LIBRARY` or `SYS$HELP`, no
    logical name; installed since 2026-12-06, and its profile is below).

    Profile on atla instead (2026-12-05): Stage 2's poc, `perf record
    --call-graph dwarf` on one performance core, the same VAX compile
    with `-import-path rtl/vax` (atla has no VAX library, so about 10%
    is compiling `Out`'s closure; ignore it):
    - The collector and allocator take 42% of the CPU at 400
      functions (0.07 s), 53% at 1,000 (0.17 s), 71% at 20,000 (8.0 s).
      There are 13, 13 and 15 collections, so it is not their number but
      their size: each traces all live data, and poc keeps every
      procedure's tree and code alive until the module is written. 40%
      of `MarkCandidate` is the cache miss reading a block's header.
      The mark stack overflows a little at 1,000 functions and more at
      20,000 (`RetraceMarkedBlocks` 5% and 20%).
    - `VaxTypes.Enter` searches one list of every external name, so is
      quadratic: 1.8% at 1,000 functions, 8% at 20,000. Hash it as
      step 2 did `SymbolTable`.
    - `Lexer.LookupKeyword`, `VaxEncoder.Find`, `VaxOpcodes.Find`: 2-4%
      each.
    - Not measured on the guest, but likely worse there: the VAX heap
      grows to 1.5 times the live data (0.9.0's memory work), not 2, so
      about twice the collections, and each touches every live page
      (55,000-60,000 page faults for 400 functions). Step 5's collector
      settings therefore come before step 4; first confirm with a V1
      that prints `GarbageCollectedHeap.CollectionCount()` and the time
      spent collecting, then weigh a bigger starting heap or growth for
      poc itself against 0.9.0's memory results, and releasing each
      procedure's tree and code once it is written.

    Confirmed on the guest (2026-12-05, a V1 with a temporary probe, since
    removed: `LIB$STAT_TIMER`'s CPU time around `CollectNow`, printed with
    `CollectionCount`, `HeapBytes` and `LiveBytes` at poc's end; one run
    each):

    | Program        | CPU     | collections | collecting  | heap    | live    |
    |----------------|---------|-------------|-------------|---------|---------|
    | hello          | 1.72 s  | 2           | 0.09 s (5%) | 0.8 MB  | 0.3 MB  |
    | 400 functions  | 101.0 s | 27          | 31.2 s (31%)| 12.7 MB | 8.0 MB  |
    | 1000 functions | 269.2 s | 29          | 103.5 s (38%)| 27.8 MB | 17.4 MB |

    Twice atla's collections, as the 1.5 growth predicts, but collecting
    is a third of the time, not the half or more atla showed (whose figure
    included allocating and zeroing, which the probe does not count). The
    other two thirds, 70 s and 166 s, are the compiler's own work as poc's
    VAX code, which step 4 addresses. Growing to twice the live data would
    save perhaps half the collecting (about 15% of the 400-function
    compile) for about a third more heap; keeping less live data would
    save collecting and memory both.

    What is live (2026-12-05, `POC_MEMORY_CENSUS=1` on atla's Stage 2
    cross-compiling the 400-function program; 64-bit sizes, the VAX's
    pointers are half as wide). The census after BenchO is written finds
    8.4 MB live in 108,000 blocks, against 0.2 MB when the module was
    checked; the guest's last collection found 8.0 MB, so this is the
    peak during generation. It stays live after the write only because
    `VaxCodeGenerator`'s globals (`module`, `scope`, `moduleScope`,
    `names`, `debugRecords`) and `VaxEncoder`'s `module` keep it until
    the next `GenerateModule`:

    | What                                                   | bytes   | share |
    |--------------------------------------------------------|---------|-------|
    | the whole syntax tree (`Designator`, the expression nodes, `AssignStatement`, `IdentDef`, ...) | ~3.7 MB | 45% |
    | `VaxImage`: `TypeSpec` 673 KB and `Variable` 641 KB (debugger descriptions of ~2,000 variables, made without `-g` too), `Relocation` 385 KB, `LineMark` 346 KB, `Routine` 141 KB, the code bytes 262 KB | ~2.5 MB | 30% |
    | `VaxInstructions`: 5,645 `Line`s, 10,442 `Specifier`s   | 1.8 MB  | 21%   |
    | untagged blocks up to 32 bytes (mostly names)          | 0.5 MB  | 6%    |

    Some records are larger than they need be: `TypeSpec`, `FieldSpec`
    and `Variable` each hold an inline `ARRAY 256 OF CHAR` name, and
    `VaxImage.Atom` allocates a new 336-byte `TypeSpec` on every call;
    `Relocation` holds an inline 32-byte name. The 5,645 lines should not
    be live: with objects and no MACRO-32 each procedure's are dropped
    once encoded (vms-memory.md step 6), and what holds these (the
    body's? the symbol lines?) is not yet found.

    What less live data would buy in time. Nearly everything poc
    allocates while generating stays live (the tree and the image only
    grow), so with the heap at 1.5 times live the collections come at
    geometric steps (27 for 400 functions, 29 for 1000), and their
    marking totals about 3 times the final live size: collecting scales
    with peak live data (31 s at 8 MB, 103 s at 17.4 MB, more than
    proportional, paging included). But once each procedure's tree and
    lines are dropped, live data stays small and level, and the
    collector's work becomes proportional to the bytes allocated, about
    2-3 bytes touched per byte allocated, whatever the live size. So
    keeping less live cuts memory (31 MB virtual peak, 56,000 page faults
    for 400 functions) and the sweep of a large heap, but cuts collecting
    only as far as allocation is retained now; allocating less helps in
    either case. First measure: a temporary counter of bytes allocated
    in `NEW`, with the collection count and ticks, to learn how much of
    the allocation is retained, before choosing among these, cheapest
    first:

    1. The debugger descriptions: one shared `TypeSpec` per atom code,
       names as `POINTER TO ARRAY OF CHAR` (or interned), and perhaps
       none without `-g` (checked against the MACRO-32 way, which the
       object must match): about 1.2 MB to 0.1 MB, in `VaxImage` and
       `VaxEncoder` alone.
    2. Find what holds the 5,645 lines and drop them once encoded: up
       to 1.8 MB.
    3. Drop each procedure's subtree once it is generated: about 3 of
       the 3.7 MB. Check first what looks at a procedure later:
       `ResolveAncestors`, `DeclarationInits`, the `Changes`/`Needed`
       analysis of nested and enclosing procedures, `-trap-location`'s
       names. Generating each procedure as it is parsed would go
       further, but poc checks the whole module first: a restructuring.
    4. Clear `VaxCodeGenerator`'s and `VaxEncoder`'s module globals once
       a module is written: trivial; helps a build of many modules (poc's
       own 44), not a one-module program.
    5. Inline names in `Relocation` and the encoder's `Label`.

    Candidate 1 done (2026-12-05, before the allocation count): the
    debugger descriptions are made only under `-g`
    (`VaxCodeGenerator.describeForDebugger`, set by the driver's `-g`:
    `DescribeLocal`, `DescribeConstants` and `WriteVariables`' data
    symbols, which nothing reads without it); `VaxImage.Atom` keeps one
    `TypeSpec` per code and `Procedure` one in all; and the names of
    `TypeSpec`, `FieldSpec`, `Variable` and `Routine` are
    `VaxImage.Text`, a `POINTER TO ARRAY OF CHAR` as long as the name
    (cut at 255 characters as before). Objects are byte for byte those
    of `main`'s Stage 2 in 39 compiles, with and without `-g`. atla's
    census after BenchO is written: 8.41 MB live to 7.00 MB (-17%),
    `TypeSpec` and `Variable` gone, `Routine` 141 KB to 38 KB; the 5,645
    `Line`s and 10,442 `Specifier`s remain, so they are not the
    data-symbol lines (candidate 2).

    On the guest (2026-12-05, the branch's V1 before and after, the
    one before kept as `DUA1:[USERS.POC.BASE21]`, run alternately, SIMH
    pinned to atla's performance cores with `taskset -acp 0-15`; CPU
    seconds, memory in pages):

    | Program        | CPU before          | CPU after           | virtual peak     | working set peak | page faults        |
    |----------------|---------------------|---------------------|------------------|------------------|--------------------|
    | hello          | 1.42, 1.39          | 0.88, 1.43          | 8,281 to 8,286   | about the same   | about the same     |
    | 400 functions  | 127.2, 124.1, 107.1 | 135.3, 113.6, 105.5 | 31,238 to 27,667 (-11%) | about 23,100 to 18,700 (-19%) | about 55,800 to 46,300 (-17%) |
    | 1000 functions | 283.9, 280.5        | 293.5, 292.0        | 61,002 to 47,621 (-22%) | about 53,000 to 42,400 (-20%) | about 157,500 to 118,700 (-24%) |

    So memory falls as the census said, but time does not measurably:
    the same image varied by nearly 20% from run to run (107 to 127 s;
    the afternoon's probe had 101 s), more than the 5% or so a 17% cut
    in live data could save from collecting a third of the time, and
    the 1,000-function program was about 3.5% slower after in both
    pairs, unexplained and inside the noise. The guest's CPU time counts
    ticks of SIMH's clock, which is calibrated against atla's wall
    clock, so atla's own load moves it; pinning did not steady it. To
    see the collector's share, time with the collection probe again
    (its ticks and live bytes) rather than the total.

    Candidate 2 needs nothing (2026-12-05). The 5,645 lines and 10,442
    specifiers are the module body's: the benchmark's body is 400
    statements `total := (total + P390(50)) MOD 1000000`, about 14 lines
    each, and with an empty body atla's census after the write has none
    of them (7.00 MB live to 4.56 MB, the body's tree included). A
    procedure's lines are already encoded and dropped as it is written;
    the body cannot be until it is done, since its prologue needs its
    frame size, so it is one list, placed in the initializer at the end.
    It is live only for that last stretch, and is large only in a program
    whose body is (as `tools/compile-speed`'s are, so these programs
    overstate a body's cost). After the write it stays live only through
    `VaxCodeGenerator`'s globals `first` and `last`, which candidate 4
    clears. Without the body, the tree is most of what is live (4.56 MB:
    `Designator`, the expression and statement nodes), then `LineMark`
    330 KB and `Relocation` 310 KB: candidate 3 next.

    Candidate 3 done (2026-12-05): `VaxCodeGenerator.Procedures` drops
    each procedure's body (`statements`, `declarations`) once it is
    generated (`ReleaseBody`). Later readers of a procedure (the module
    descriptor's commands, `EnterInterface`) read only its heading, and
    the driver parses and checks a module again before generating it, so
    nothing reads the body again. Objects are byte for byte those of
    `main`'s Stage 2 in 39 compiles, with and without `-g`. atla's census
    after the write: the 400-function program 7.00 MB live to 3.89 MB
    (-44%; 8.41 MB on `main`), the heap 16.1 MB to 15.0 MB; the
    1000-function one 21.1 MB live on `main` to 9.86 MB with candidates
    1 and 3, the heap 55.4 MB to 39.7 MB. What is left after the write is
    the module body's tree and lines (candidates 2 and 4) and the image.
    On the guest (2026-12-05, SIMH on atla's P-cores, V1 of each, the
    runs interleaved; CPU in seconds, the peak virtual size in pages):

    | Program        | Candidate 1         | Candidates 1 and 3  | Change   |
    |----------------|---------------------|---------------------|----------|
    | hello          | 1.24, 1.29 s        | 1.23, 1.21 s        | none     |
    | 400 functions  | 103.2, 101.7, 102.2 | 96.0, 96.7, 97.6    | -5%      |
    |   peak, faults | 27,667; 45,500      | 21,344; 36,500      | -23%, -20% |
    | 1000 functions | 282.9, 328.5        | 269.0, 273.2        | -5% to -6% |
    |   peak, faults | 47,621; 113,800     | 38,160; 92,000      | -20%, -19% |

    (`main`'s peaks were 31,238 and 61,002 pages, so candidates 1 and 3
    together take a third off the 400-function compile's and over a
    fifth off the 1000-function one's. The 328.5 s run is an outlier:
    candidate 1's earlier two were 293.5 and 292.0 s.) Less to trace
    makes each collection cheaper, yet CPU time falls by only about 5%,
    so most of the time is spent outside the collector (its share is not
    yet measured).

    Candidate 4 done (2026-12-06): the driver's `EmitModule` calls
    `VaxCodeGenerator.ReleaseModule` once a module's files are written,
    which drops what `GenerateModule` kept in its globals (the tree and
    scope, `first`/`last` and `out`, the names, strings, descriptors and
    the rest; `allocates` and the options stay), and `VaxEncoder.Finish`
    no longer keeps the image it returns. Before, they stayed live until
    the next module was generated, or to the end. Objects and MACRO-32
    are byte for byte those of `main`'s Stage 2: 35 of each compiled one
    to a run, with and without `-g`, and 34 with all of `rtl/vax` in one
    `-compile`. atla's census after the write: the 400-function program
    3.89 MB live to 0.82 MB, the 1000-function one 9.86 MB to 2.24 MB;
    the heap is unchanged (15.0 MB, 39.7 MB), its peak being before the
    write, so a single-module compile gains nothing in time from it; a
    build of several modules (poc's own on the guest) no longer carries
    one module's leftovers through the next one's checking.

    Collecting after candidates 1-4 (2026-12-06, the same temporary
    probe on a V1 of the branch, since removed, now also counting the
    sweep's CPU time and every allocation's block bytes; one run each,
    the earlier probe's figures in brackets):

    | Program        | CPU             | collections | collecting          | of it sweeping | allocated               | heap           | live           |
    |----------------|-----------------|-------------|---------------------|----------------|-------------------------|----------------|----------------|
    | hello          | 1.27 s          | 2           | 0.06 s              | 0.01 s         | 0.7 MB, 1,592 blocks    | 0.8 MB         | 0.3 MB         |
    | 400 functions  | 97.4 s (101.0)  | 31 (27)     | 26.8 s, 27% (31.2)  | 6.2 s          | 41.2 MB, 581,382 blocks | 7.5 MB (12.7)  | 4.7 MB (8.0)   |
    | 1000 functions | 265.8 s (269.2) | 32 (29)     | 95.6 s, 36% (103.5) | 17.1 s         | 102.8 MB, 1,450,789 blocks | 16.1 MB (27.8) | 10.1 MB (17.4) |

    Peak live data is 40% lower, but collecting only 14% and 8% less, in
    more collections. As predicted, collecting now follows the bytes
    allocated: about nine tenths of what poc allocates soon becomes
    garbage (41 MB allocated, 4.7 MB live at the end), and with the heap
    grown to 1.5 times the live data a collection comes each time half
    the live data's size more has been allocated, and costs about the
    live data's size to mark plus the heap's to sweep. So the
    collector's total is about the bytes allocated over
    `growthDivisor`'s margin, whatever the live size. Two ways on, which
    multiply:
    - Allocate less: 41 MB, about 100 KB for each procedure of the
      400-function program, in blocks of 74 bytes on average. Where it
      goes is not measured yet; a count by type tag on atla (the same
      compile cross to VAX, the count in `rtl/llvm`'s heap) would say.
    - Grow the heap to twice the live data (`growthDivisor` 1), for poc
      on VMS or for every VMS program. Half the collections would save
      about 13 s of the 400-function compile (14%) and 48 s of the
      1000-function one (18%), for heaps of about 9.4 MB and 20 MB, still
      below the 12.7 and 27.8 before candidates 1-4. But the 0.9.0 work
      measured factor 2 against 1.5 on Stage 1's build
      (`vms-memory-results.md`, step 7 item 1): 4% less CPU for 55% more
      page faults; paging eats part of the gain. Measure it on these
      programs before choosing.
    The rest, 70.6 s and 170.2 s, is poc's own work outside the
    collector, unchanged by candidates 1-4 (69.8 s and 165.7 s before):
    steps 3 and 4.

    What is allocated (2026-12-06, a temporary count by type tag in
    `rtl/llvm`'s `AllocateFrom`, reported through `MemoryCensus`, since
    removed; Stage 2 on atla, the 400-function program cross to VAX with
    `-import-path rtl/vax`, 64-bit sizes; tags `MemoryCensus` does not
    name found with `nm`). 58.5 MB in 592,000 blocks (the guest's count
    was 581,000 blocks, 41 MB at its narrower pointers): 11.7 MB until
    every module is checked, 46.7 MB generating and writing BenchO:

    | What                                                        | bytes   | blocks  | each  |
    |-------------------------------------------------------------|---------|---------|-------|
    | `VaxInstructions.Line` (generating)                         | 10.6 MB | 73,676  | 144   |
    | `VaxInstructions.Specifier` (generating)                    |  9.7 MB | 100,823 | 96    |
    | `VaxCodeGenerator.Operand` (generating)                     |  8.4 MB | 40,417  | 208   |
    | `Types.Value` (6.0 MB generating, 2.8 MB checking)          |  8.8 MB | 24,082  | 368   |
    | the syntax tree and its scopes, BenchO's parsed three times |  ~11 MB |         |       |
    | `VaxEncoder.Fixup` and `Label`                              |  2.5 MB | 28,832  | 80, 96 |
    | blocks without a tag up to 64 bytes (names, texts)          |  4.1 MB | 122,000 |       |
    | `VaxImage.Relocation`, `LineMark`, the rest                 |  ~3 MB  |         |       |

    So, per procedure of the program: 184 lines, 252 specifiers, 101
    operands and 41 constant values. Where bytes can go:
    - `Types.Value` holds `realText` inline, `ARRAY stringValueLength +
      1 OF CHAR`, 256 bytes, for a real numeral's own text, empty in
      every other value. As a `Lexer.Text` (NIL when empty) a Value is
      112 bytes, not 368: about 6 MB less here, and on the VAX, whose
      pointers are narrower but whose 256 bytes are not, about 7 of the
      41 MB (17%). A change to the front end and both back ends
      (`realText` in `ConstantEvaluator`, `Types`, `VaxCodeGenerator`,
      `VaxInstructions`, `VaxEncoder`, `LLVMCodeGenerator`). Most of the
      generator's 16,405 Values come from `ConstantEvaluator.Evaluate`
      and `IsConstantExpr`, 33 calls in `VaxCodeGenerator`, which make a
      new Value each time an expression is asked about.
    - BenchO is parsed and checked three times: twice before every
      module is checked (13,601 `Designator`s for each, beside the
      imports'), and once again by `CheckVaxModule` before generating it
      (which vms-memory.md step 5 chose, to drop each module's tree
      between checking and generating). Why twice before is not yet
      known; one parse is about 3.5 MB. (Found 2026-12-06: `ReadMembers`
      parsed each file named whole only to learn its module's name, and
      `RegenerateInterfaces` checked it before `DiscoverModule` or
      `CheckVaxModule` did again. The second is gone with bug 44
      (`doc/history/ongoing-work.md`, 44: the last module checked is kept
      for writing), and `ReadMembers` now parses only the header,
      `MODULE` and the import list, `RegenerateInterfaces` reporting the
      rest's errors, so BenchO is parsed once. Its VAX `-compile` on
      atla: 1.763 billion instructions, 1.562 after bug 44's change, 1.476
      after this one; the output is unchanged. An error in the header
      itself now gets only the header's errors, not those that followed
      from them in the rest of the file.)
    - `VaxCodeGenerator.Operand` holds `realText` inline too, 33 bytes,
      used by an immediate real only: about 1.3 MB. (Done 2026-12-06:
      a `VaxInstructions.Text`, NIL but for an immediate real, made by
      `RealImmediate` and never changed in place, since an operand
      copied whole shares it; an integer made real gets its text from
      `IntegerRealImmediate`. Objects, `-g` objects and MACRO-32 for
      `rtl/vax`, BenchO and the VAX fixtures with reals, 81 modules,
      are unchanged, as are the messages. BenchO's VAX `-compile` on
      atla: 1.476 billion instructions before, 1.444 after.)
    - The lines and specifiers, 20 MB, are the code itself: fewer only
      with fewer instructions (step 4), or smaller records.

    `Types.Value.realText` a `Lexer.Text` (2026-12-06): NIL when the
    value has no numeral, a new text for a negation
    (`ConstantEvaluator.NegatedRealText`), never changed in place, since
    a copied Value shares it. Objects, `-g` objects and MACRO-32 for
    `rtl/vax` and BenchO, and the LLVM IR of every fixture source with
    a real numeral (728 files), are unchanged; a numeral longer than 255
    characters is now kept whole, not cut off. V1 on the guest, without
    the probe (so the collector's share is not measured):

    | Program        | CPU before | CPU after       | page faults      | peak virtual pages |
    |----------------|------------|-----------------|------------------|--------------------|
    | 400 functions  | 97.4 s     | 93.1 s (-4.5%)  | 37,665 → 34,506  | 21,348 → 19,903    |
    | 1000 functions | 265.8 s    | 242.4 s (-8.8%) | 90,503 → 100,879 | 38,227 → 40,128    |

    ("Before" is the run with the probe, whose own cost is small.)
    Page faults vary from run to run by about a tenth. The higher peak
    for 1000 functions is where the last collection falls (a trace of
    every collection, in copies of the tree, before and after): 105.3
    MB allocated becomes 91.4 (-13%), in 28 collections, not 32, with
    the same live data, about 6.8 MB, for most of the compile; at the
    end the live data climbs, from 6.8 MB to over 10, and the last
    collection, at 89.3 MB, not 102.0, comes later in that climb (10.46
    MB live, not 9.85), so the heap, never shrunk, ends at 1.5 times
    that: 16.7 MB, not 15.7, the 1,962 more pages. For 400 functions it
    fell the other way (6.6 MB, not 7.3). The climb at the end, about
    3.6 MB, sets the peak: a candidate of its own.

    The climb (2026-12-06, `MemoryCensus.Take` called from
    `VaxCodeGenerator` through a temporary hook, Stage 2 on atla, the
    1000-function program, 64-bit sizes): 9.6 MB live after the
    procedures, 14.7 MB after the module body's statements, 15.2 MB at the
    end of `GenerateModule`, 9.9 MB after `VaxEncoder.Finish`. The 5.1 MB
    at the body is its own lines, 14,038 `VaxInstructions.Line` and 26,042
    `Specifier`s: the body calls each of the 1000 functions, and the init
    routine is the one routine whose lines are generated whole, then kept
    until it is emitted at the end, after the tables. Through the
    procedures, too, live data grows slowly (5.8 to 6.9 MB on the guest):
    `VaxEncoder`'s `Label` and `Fixup` records (3.4 and 2.4 MB at the end
    on atla), kept until `Finish`.

    Tried: encoding the init routine aside as soon as it is made, as
    `AddProcedure` does each procedure, so its lines go before the tables
    are written. The output is unchanged (objects, `-g`, MACRO-32), but the
    guest's trace of every collection is identical, collection for
    collection, and so is the peak (40,134 pages): the last collection
    falls while the body is still being generated, with its lines all
    live, which no later encoding can help. Lowering this peak needs the
    body's lines encoded as they are made (a statement or so at a time),
    or fewer of them; the encoder's labels and fixups could be resolved
    and dropped at each routine's end. Neither is done.

    Parsing once (bug 44's change and `ReadMembers`' header-only parse)
    and `Operand.realText` as a pointer, V1 on the guest (2026-12-06,
    `37a882f1`, two runs each, without the probe), against the
    `Types.Value.realText` run above:

    | Program        | CPU before | CPU after               | page faults                | peak virtual pages |
    |----------------|------------|-------------------------|----------------------------|--------------------|
    | hello          | 1.52 s     | 1.26, 1.33 s            | 3,130 → 3,114, 2,919       | 8,287 → 8,290      |
    | 400 functions  | 93.1 s     | 77.5, 76.6 s (-17%)     | 34,506 → 32,973, 34,006    | 19,903 → 21,130    |
    | 1000 functions | 242.4 s    | 216.4, 215.3 s (-11%)   | 100,879 → 102,252, 103,288 | 40,128 → 40,796    |

    The two runs of each agree within 1.2%, but the earlier run was a
    different session, so the cut is less certain than that. The peaks
    rise a little (6% and 2%), likely the last collection falling later
    again, as with `Types.Value.realText`; not traced.

    PCA on the guest (2026-12-06, PCA 3.0-8, V1 at `37a882f1` linked
    with `SYS$LIBRARY:PCA$OBJ.OBJ`, PC sampling, `-compile`): of hello's
    136 samples 72% and of the 400-function program's 9,087 samples 47%
    fall in `POCRTL\POC_CMOD`, PCA's bucket for everything from that
    symbol to the next, which holds `PocRtl.mar`'s `DIVMOD`: the 64-step
    bit-by-bit quadword division behind `POC_HDIV`, `POC_HMOD`,
    `POC_CDIV` and `POC_CMOD`, each a `CALLS` saving ten registers. poc
    is built under `-OC`, so each of its `LONGINT` `DIV`s and `MOD`s is
    one, the collector's (`(low + high) DIV 2`, `header DIV inUseFlag
    MOD 2`, `GetWord(block) DIV sizeUnit`, `need DIV granule`) and
    `VaxTypes.MultiplyByPrime`'s (`DIV 256`, `MOD 256`) among them.
    `GarbageCollectedHeap`'s own procedures are another 36% of the
    400-function program (`ChunkOf` 5.5%, `GetWord` 5.2%), nothing else
    over 3%.

    Done on branch `quad-divmod`: a quadword `DIV` or `MOD` by a constant
    power of two is in-line (`VaxCodeGenerator.QuadDivModByPowerOfTwo`:
    `ASHQ`, and a mask for an unsigned type's sign bits; `MOD` the low
    bits by `BICL3`), for `LONGINT` under `-OC`, `HUGEINT`, `CARD64` and
    `CARD32`; and `DIVMOD` divides two sign-extended longwords (for the
    unsigned ones, both below 2^31; never by -1) with one `DIVL3` and
    the floor, not the loop.

    Later, smaller (found in that work):
    - `CARD32` `DIV`/`MOD` by a power of two widens to a quadword for
      `ASHQ` and `BICL2`; a longword sequence (`EXTZV`, or `BICL3` for
      `MOD`) would be shorter.
    - A divisor of 1 still writes `ASHQ #0` (and, for `MOD`, a `BICL3`
      of every bit): `DIV 1` could be nothing, `MOD 1` a `CLRQ`.
    - The result goes to the dividend's register or a new one, never
      straight to the assignment's target, so a `MOVQ` may follow.

    V1 on the guest at `971281fc` (2026-12-06, the same programs and
    command file, two runs each, without the probe), against `37a882f1`:

    | Program        | CPU before   | CPU after             | page faults                  | peak virtual pages |
    |----------------|--------------|-----------------------|------------------------------|--------------------|
    | hello          | 1.26, 1.33 s | 1.02, 0.62 s          | 3,114, 2,919 → 2,876, 3,358  | 8,290 → 8,288      |
    | 400 functions  | 77.5, 76.6 s | 48.4, 46.0 s (-38%)   | 32,973, 34,006 → 34,139, 36,924 | 21,130 → 21,092 |
    | 1000 functions | 216.4, 215.3 s | 139.2, 138.1 s (-36%) | 102,252, 103,288 → 107,744, 113,358 | 40,796 → 40,786 |

    PCA, the 400-function program: 5,761 samples, not 9,087;
    `POCRTL\POC_CMOD` (`DIVMOD`) 184 of them (3.2%), not 4,271 (47%);
    `POCRTL` in all 465 (8.1%). `GarbageCollectedHeap` is now 65% (3,732
    samples: `ChunkOf` 10.4%, `GetWord` 9.3%, `TakeFromFreeList` 6.3%,
    `TraceBlock` 5.1%, `PutWord` 4.5%, `AllocateNow` 4.1%, `IsInUse`
    3.7%, `MarkCandidate` 3.2%), then `VaxTypes.MultiplyByPrime` 3.2%,
    nothing else over 3%. Hello's 44 samples are too few to rank. The
    collector is next.

    PCA, poc compiling itself as V2 does (2026-12-06, V1 at `971281fc`
    linked with `PCA$OBJ.OBJ`, `-OC -target vax-dec-vms -build poc.Mod`
    in a copy of `[.BOOTSTRAP.V1]`'s sources): 333 s of CPU, 5 min 40 s
    elapsed, 41,522 page faults, peak 30,867 virtual pages; 33,680
    samples. By module: `GarbageCollectedHeap` 35.8%, `PocRtl` 13.3%,
    `ModuleInterface` 11.9%, `VaxTypes` 9.8%, `Files` 7.6%, `Lexer`
    6.1%, `Names` 3.6%, the rest of the back end 1.2-2.2% each. By
    routine: `ModuleInterface.HashChar` 10.8%, `VaxTypes.MultiplyByPrime`
    7.0%, `ChunkOf` 5.3%, `TakeFromFreeList` 4.8%, `POC_HMUL` 4.0%,
    `GetWord` 3.8%, `POC_CMOD` 3.5%, `AllocateNow` 3.4%, `POC_STRCMP`
    3.2%. Unlike the generated programs, poc's own compile spends about
    a fifth of its time hashing: both procedures compute FNV-1a-64 a
    byte at a time over arrays of eight byte-sized `LONGINT`s, portable
    to voc and both size models, `HashChar` with a bit-by-bit XOR loop
    and eight multiplications and sixteen `DIV`/`MOD`s per input byte
    (every byte of each `.sym` file, for its key: `HashFileBytes`),
    `MultiplyByPrime` with 36 multiplications per byte of each name it
    mangles (`AppendHash`), and under `-OC` each multiplication is a
    `POC_HMUL` call. How often each runs per module (a key computed
    more than once per `.sym` file, a name mangled more than once) is
    not traced.

    Next candidate, before the collector: the same hashes on wider
    limbs (four 16-bit ones in `INTEGER`s, whose products and carries
    fit its 32 bits under `-OC`, so longword `MULL`s and `ADDL`s, not
    `POC_HMUL` calls; poc is only ever built under `-OC`, which its
    64-bit `LONGINT` arithmetic already needs, and under `-O2` the code
    need only type-check, `make check-o2`, so a comment at the
    procedure says it is right only where `INTEGER` has 32 bits), the
    XOR by a
    table or `SET`s rather than bit by bit, one shared procedure for
    both modules, and fewer calls if the trace shows repeats; every
    key and mangled name unchanged, which the fixtures' expected `.mar`
    files and the symbol keys check.

    Done on the branch `hash-limbs` (2026-12-06; merged into `main` as `7442a60f` and pushed; rackhir and sadric, arm64, passed it): both
    hashes on four 16-bit limbs in `INTEGER`s, every key and mangled
    name unchanged. The gate passed on atla, cymoril, artos and alerik
    (566 fixtures each, Stage 1 = Stage 2). On the guest, V1 built from
    the branch against V1 at `971281fc`, CPU in seconds, two runs each:
    hello 1.02 and 0.62 to 0.29 and 0.27, the 400-function program 48.4
    and 46.0 to 45.1 and 46.6 (no change: it imports little), the
    1000-function one 139.2 and 138.1 to 138.0 and 139.3; page faults
    and peak memory about the same. poc compiling itself: 222.9 and
    225.2 s of CPU, against 333 s in the PCA run of `e959b7ea` (whose
    sampling adds some overhead; the plain timing of the old V1 was
    lost, its copy failing, and `vax-stages` has since replaced that
    V1), so about a third less, more than the fifth the profile put in
    hashing, part of it PCA's own cost.

    How often they run (2026-12-06, temporary counters in a scratch copy
    of `4bc5be63` built by voc, cross-compiling poc for the VAX as
    `tools/bootstrap/vax-v1 -vax-objects` does, 44 modules): a `.sym`
    key 935 times for 44 modules, 1,524,167 bytes hashed where 72,844
    would do (21 times as many: `LineOutput`'s 67 times, `Err`'s 49,
    `Types`' 33), and a name mangled 21,974 times for 2,270 names,
    481,621 characters where 55,101 would do (8.7 times: `Err.String`
    653 times, `GarbageCollectedHeap.Allocate` 318). The imported
    modules' cache (`SemanticActions`' `LoadedModule` list) lasts one
    module's compilation, so every `.sym` is read, hashed and parsed
    again for each module of a `-build` that imports it, directly or
    not. Candidates, in this order:
    - The key of a `.sym` path kept for the run (`RecordKey`), which
      `Write` replaces when poc rewrites it, and each full name's
      symbol kept in a table (`VaxTypes.MakeSymbol`, about 100 KB):
      about 90-95% of the hashing gone, perhaps 15-18% of poc's
      compile of itself on the guest. Done on the branch `hash-cache`
      (2026-12-07; merged into `main` as `586ff564` and pushed; rackhir and sadric, arm64, passed it):
      `RecordKey` takes the key already found for a path read (one poc
      has written is always hashed), and `MakeSymbol` keeps each symbol
      in a table of 1024 buckets; every key and mangled name unchanged.
      The gate passed on atla, cymoril, artos and alerik (567 fixtures
      each, Stage 1 = Stage 2). On the guest, V1 from the branch
      against V1 from `e66a3b1b` (C, below), CPU in seconds, two runs
      each: hello 0.23 and 0.54 against 0.30 and 0.47 (noise), the
      400-function program 36.6 and 36.3 against 41.1 and 40.5 (-11%,
      its peak virtual memory 18,056 pages against 21,457), the
      1000-function one 107.6 and 106.3 against 119.0 and 117.7
      (-10%), poc compiling itself 191.6 and 192.6 against 222.7 and
      223.1 (-14%). Since 0.17.0 the two programs have gone from 97.2
      and 279.7 s to about 36 and 107 s, poc compiling itself from
      about 333 s to about 192.
    - Later, deeper: one parsed interface per imported module for the
      whole `-build`, if the symbol table's objects can be shared
      between compilations; much of `Files`' 7.6% and `Lexer`'s 6.1%.
      Design (2026-12-06, from reading the code; nothing measured yet):
      - Where the reading happens. `-build` checks each module of the
        program twice from its source: `RegenerateInterfaces`, after its
        imports, before writing its `.sym`, and again for its code
        (`DiscoverModule` on LLVM, `CheckVaxModule` on the VAX, which
        keeps only headers in between to save memory: `vms-memory.md`,
        step 5). Each of those `CheckModule` calls starts an empty
        `LoadedModule` list, so it parses and checks its module's whole
        import closure from the `.sym` files again: about 2 × 44 closures
        for poc compiling itself.
      - Sharing is already done. Step 1's `libraryInterfaces` keeps a
        library module's parsed, checked interface from one `CheckModule`
        to the next, and every module of a program compiled since then
        has shared those scopes, types and objects, both back ends
        included. The back ends' per-type state holds across modules:
        LLVM's `backendIndex` is numbered for the whole run, by the
        record's module and name (`LLVMTypes.StructIndex`), and
        `VaxObjectWriter`'s `index` is on its own `VaxImage` types, not
        the front end's. Records whose sizes `MemoryLayout` caches depend
        only on the size model, fixed for the run.
      - The difference for a module that is not a library's: its `.sym`
        can be rewritten during the run, and once it has been, every
        interface read before that names a stale copy. In
        `RegenerateInterfaces`' order (imports first) nothing reads a
        module's `.sym` before it is written, and nothing writes one
        afterwards, so in a `-build` no entry would ever go stale; but
        the cache must not depend on that. So: one run-wide list of
        interfaces (library ones as now; others under their `.sym`
        path), an entry taken only when its path is the one the lookup
        finds now (a name can be a library's, an import path's, or a
        module on the command line, as `InLibrary` already guards for
        libraries), and `ModuleInterface.Write` of `M` drops `M`'s entry
        and every entry importing it, directly or through another
        dropped one. As now, only an interface checked without an
        error is kept, so a `.sym`'s errors are still reported, under
        its name, each time it is read.
      - What it costs. Every interface stays live for the whole run, not
        one module's compile: for poc, 44 `.sym` files of 72,844 bytes,
        a parsed tree and scope perhaps ten to twenty times that, a
        megabyte or so; more for the collector to mark at each
        collection, against far less allocated between collections.
        `-verbose` lists each `.sym` once, not once per read (check its
        fixtures). On the VAX, measure peak memory with the CPU.
      - Measured (2026-12-06, a scratch copy of `4bc5be63` built by voc
        with counters, cross-compiling poc for the VAX as `tools/
        bootstrap/vax-v1 -vax-objects` does, on atla): 89 `CheckModule`
        calls parse 888 `.sym` files, 1,449,056 bytes, where 43 files of
        72,474 bytes would do (20 times as many: `LineOutput`'s 66 times,
        `RealDigits`' 56, `FormattedText`'s 54). With one `LoadedModule`
        list for the whole run in place of one per `CheckModule` (crude:
        no path check, nothing dropped on `Write`), 43 parses, the 89
        files written byte for byte the same, and three runs each 0.84,
        0.82, 0.83 s to 0.64, 0.63, 0.61 s (-24%), peak resident
        memory 14.2-14.7 MB to 13.0-14.1 MB (less garbage, and the kept
        interfaces are small). Not yet timed on the guest.
      - Steps: the cache; the
        gate; guest timing of poc compiling itself, the two benchmark
        programs and hello, with page faults and peaks. Not in this
        candidate: keeping each module's own checked scope from
        `RegenerateInterfaces` for its code (as `KeepChecked` does for
        command-line modules), which halves the source checks but holds
        every body at once, what `vms-memory.md` step 5 removed.
      - Done on the branch `interface-cache` (2026-12-07; merged into
        `main` as `9c255271` and pushed; rackhir and sadric, arm64,
        passed it). `SemanticActions` keeps, for
        the run, each interface checked without an error, with its
        scope and the kept interfaces it imports. In place of
        `Write` dropping entries, an entry is reused only while the
        `.sym` a lookup would open now (`ModuleInterface.Locate`) has
        the same path and key (`RecordKey`'s), and each interface it
        imports is still the kept, valid one for its name: a `.sym`
        rewritten with new contents is read again, with its importers,
        and one rewritten byte for byte keeps them. poc's Stage 0
        build reads 46 `.sym` files where it read 1051, every object
        and `.sym` the same; `-verbose`'s fixtures unchanged. The gate
        passed on atla, cymoril, artos and alerik (567 fixtures each,
        Stage 1 = Stage 2). On the guest, against `33eee56c`, CPU in
        seconds, two runs each: hello 0.69 and 0.23 against 0.29 and
        0.20 (noise), the 400-function program 22.1 and 22.3 against
        24.4 and 23.4 (-7%), the 1000-function one 62.0 and 62.0
        against 66.4 and 64.4 (-5%), poc compiling itself 128.9 and
        128.8 against 155.2 and 154.2 (-17%; since 0.17.0, 222.7 to
        128.9, -42%). Peak virtual memory compiling itself 27,265
        pages against 26,722 (+2%), the two programs' 18,068 and
        37,418 against 21,454 and 37,514; page faults about as at
        `33eee56c`.

    The collector on VAX/VMS, from its MACRO-32 (2026-12-06): the
    algorithms are sound; the time goes in how the source meets a
    compiler that does not inline. Every accessor is a `CALLG` with its
    argument list, locals cleared and parameters copied into the frame
    (`GetWord`, `PutWord`, `GetByte`, `IsInUse`, `IsMarked`,
    `BlockBytesOf`, `SetStartBit`; `ChunkField` a call that calls
    `GetWord`): one `MarkCandidate` of a live pointer makes about 18
    calls, and `AllocateNow` clears an object with one `PutWord` call a
    longword. A longword `DIV` or `MOD` by a power of two is a `DIVL3`,
    `MULL3`, `SUBL3` and a floor fix-up (`IsInUse` does two to test a
    bit; `(low + high) DIV 2`, `need DIV granule`); `word` is a
    variable, so `i * word` is a `MULL3` from memory; and
    `TakeFromFreeList` steps through up to 32 empty size classes.
    Candidates, by estimate from the PCA shares, not measured:
    - A: the hot paths (`ChunkOf`, `FindBlock`, `MarkCandidate`,
      `TraceBlock`, `TakeFromFreeList`, `AllocateNow`, `SweepChunk`)
      with `SYSTEM.GET`/`PUT` in-line, header bits by `IN
      SYSTEM.VAL(SET, header)` (a `BBC`/`BBS`), `word` a constant:
      perhaps half the collector, 25-35% of the 400-function program,
      12-18% of poc's compile of itself.
    - B: a new object cleared by `MOVC5` (a routine in `PocRtl.mar`).
    - D: a `SET` of the non-empty size classes, so one test passes the
      empty ones.
    - E: `ChunkOf` tries the last chunk it found first.
      Done on the branch `chunkof` (2026-12-07; merged into `main` as
      `2bb6e574` and pushed): `ChunkOf`, and its copy in line in
      `MarkCandidate`, keep the chunk they last found, its first block
      and the length of its block area, which never change, so a word
      inside that block area skips the search; the bump pointer is
      read each time, since the sweep may lower it (`EndRun`). The
      gate passed on atla, cymoril, artos and alerik (569 fixtures
      each). On the guest, E's V1 and main's (`a0afa3a4`) alternating
      in one run, four times each for the programs (B E, E B, B E, E
      B) and twice for the self-compile (B E E B): the 400-function
      program 19.72 to 18.48 s of CPU (-6%), the 1000-function one
      58.58 to 52.84 s (-10%), poc compiling itself 113.23 to 107.07 s
      (-5.4%); page faults and peak virtual memory the same within
      the runs' spread (the faults vary by about 5% from run to run
      and drift up over a session). The figures first recorded here
      and in `b80cb21e`'s message (-21%, -21% and -16%, and page
      faults up 43% and 18%) came from timing main's V1 and then E's,
      one after the other: main's runs were about 15% slow, since the
      guest's CPU time follows the host's load, and their faults
      happened to be low. Guest timings now alternate the two images
      in one run.
    - F: the block area 2 times the live data, as on LLVM, not 1.5:
      4% of CPU for 22% more peak memory on 2026-10-23, more now that
      the collector's share is bigger; a memory trade, so only to be
      measured again.
      Done on the branch `heap-growth` (2026-12-08; merged into `main`
      as `657fc6ec` and pushed): `GrowAfterCollection` makes the block
      area twice the live data, and `growthDivisor` is gone. The gate
      passed on cymoril, artos and alerik (569 fixtures each) and on
      atla but for `vax-tasks-terminal`, the busy guest's flake, which
      passed twice alone, and `make check-opt2`. On the guest, F's V1
      and E's alternating in one run (E F, F E, E F, F E for the
      programs, E F F E for the self-compile): the 400-function
      program 17.49 to 16.39 s of CPU (-6%), peak virtual memory
      18,076 to 24,051 pages (+33%); the 1000-function one 50.22 to
      43.04 s (-14%), 37,565 to 43,304 pages (+15%); poc compiling
      itself 105.0 to 100.6 s (-4%), 26,981 to 28,470 pages (+5.5%,
      13.2 to 13.9 MB). Page faults rose 56% and 47% on the two
      programs, the larger heap's new pages, and 2% on the
      self-compile. Kept (the user, 2026-12-08): poc itself now needs
      far less than in October, so the memory costs it little.
    - C, in the compiler: a longword `DIV` or `MOD` by a constant power
      of two in-line (`ASHL #-k` is already the floor `DIV`, `BICL3`
      the floor `MOD`), as `971281fc` did for quadwords; every program
      gains, and in the collector it overlaps A.
    Order chosen (the user, 2026-12-06): the hash caches, then A, B
    and D, then C.

    C done on the branch `longword-divmod` (2026-12-06; merged into
    `main` as `e66a3b1b` and pushed; rackhir and sadric, arm64, passed
    it): `LongDivModByPowerOfTwo` in `VaxCodeGenerator`, `DIV` an `ASHL
    #-k` (with a `BICL2` of the k sign bits for a `CARD32`), `MOD` a
    `BICL3`/`BICL2` of bits k up; fixture `vax-longword-divmod`. The
    gate passed on atla, cymoril, artos and alerik (567 fixtures each,
    Stage 1 = Stage 2). On the guest (2026-12-07), V1 from `e66a3b1b`
    against V1 from `7442a60f` (hash-limbs, above), CPU in seconds, two
    runs each: hello 0.30 and 0.47 against 0.29 and 0.27 (noise), the
    400-function program 41.1 and 40.5 against 45.1 and 46.6 (-11%),
    the 1000-function one 119.0 and 117.7 against 138.0 and 139.3
    (-15%), its peak virtual memory 37,511 pages against 40,708; poc
    compiling itself 222.7 and 223.1 against 222.9 and 225.2 (no
    change: it collects far less). The gain grows with the heap, so it
    is mostly the collector's `DIV`s and `MOD`s (21 of
    `GarbageCollectedHeap`'s 28 `DIVL3`s gone), where it overlaps A,
    so A's gain is to be measured against this V1. Since 0.17.0 the two programs have gone from 97.2
    and 279.7 s to about 41 and 118 s.

    A, B and D done on the branch `vax-collector` (2026-12-07; merged
    into `main` as `40f4ec36` and pushed; rackhir and sadric, arm64,
    passed it, at `33eee56c`): `GarbageCollectedHeap`'s hot
    paths read and write with `SYSTEM.GET`/`PUT` in line and test a
    header's flags as bits of a `SET`, `word` is a constant (A); a block
    of more than 64 bytes is cleared by `POC_ZERO`, a `MOVC5` routine in
    `PocRtl.mar`, a smaller one in line (B); `nonEmptyClasses` passes the
    empty size classes (D). The expected `GarbageCollectedHeap.mar` of
    `vax-collector` and `vax-files` reviewed by the user. The gate passed
    on atla, cymoril, artos and alerik. On the guest (2026-12-07), V1
    from the branch (without the hash caches) against V1 from
    `e66a3b1b`, CPU in seconds, two runs each: hello 0.29 and 0.20
    (noise), the 400-function program 24.4 and 23.4 against 41.1 and
    40.5 (-41%), the 1000-function one 66.4 and 64.4 against 119.0 and
    117.7 (-45%), poc compiling itself 155.2 and 154.2 against 222.7 and
    223.1 (-31%), above the estimate for A alone. Peak virtual memory
    unchanged, but page faults up: about 33,000 to 54,000, 112,000 to
    195,000 and 42,000 to 51,000 (not yet explained; perhaps `MOVC5`'s
    clearing or the new order of allocation touching more pages).
    Since 0.17.0 the two programs have gone from 97.2 and 279.7 s to
    about 24 and 65 s (-75% and -77%), before the hash caches' gain.

    What A, B and D leave, from the `GarbageCollectedHeap.mar` of the
    branch `vax-collector` (2026-12-06, written by `main`'s poc, so
    without C): `MarkCandidate`, `PopClass` and `TakeFromBump` make no
    call; `TraceBlock`, `MarkFromStack` and `MarkRange` call only
    `MarkCandidate`, and only for a word in the heap's range;
    `SweepChunk` only `EndRun`; `AllocateNow` none when the size
    class's list has a block. Two candidates the code shows, in the
    VAX back end, so every program gains (added with the user,
    2026-12-06):
    - G: `IN` as a condition branches from its `BBS`/`BBC`. Now an `IF
      k IN s` makes the `BOOLEAN` in `R0` and tests it, `CLRB`, `BBC`,
      `MOVB #1`, `BLBS`, `JMP`, where one `BBC` to the false label would
      do (`MarkCandidate`'s header test is two of these). The same holds
      for any condition the back end now evaluates into `R0` first:
      check which of `IN`, `ODD`, comparisons of `SET`s and the like do,
      and branch on the condition codes or the bit directly. Survey
      of `VaxCodeGenerator` (2026-12-06): `JumpOn` branches directly
      only for relations and `&`, `OR`, `~`; everything else goes
      through `JumpOnValue` (`BLBC`/`BLBS` over a `JMP`). New `JumpOn`
      cases: `IN` (`In`, `In64`: the range check to the false target,
      then `BBC`/`BBS` to the target), `ODD` (`BLBC`/`BLBS` on the
      operand, not `BICB3` into a flag), `IS` (`TagTest`'s compares
      to the false target) and HUGEINT relations (`QuadRelation`'s
      branches aimed at the targets, no flag); a `BOOLEAN` variable is
      already one `BLBx`, and a call needs its value.
      Done on the branch `vax-jumpon` (2026-12-07; merged into `main`
      as `a3041c7a` and pushed; rackhir and sadric, arm64, passed
      it, at `57f8c4d5`): `JumpOn` cases for `IN` (`SET` and
      `SET64`), `ODD`, `IS` and the `HUGEINT`/`CARD64` relations, each
      test split into a branch-only core and its unchanged value form;
      `BBS` added to `VaxOpcodes` (it was missing, and its entry
      reorders `vax-encoder-forms`). New fixture
      `llvm-jump-conditions`, in the guest suite under `-O2` and `-OC`,
      checks every condition form against the value form. In the 18
      changed expected `.mar` files, reviewed by the user, 180 `BLBS`,
      170 `MOVB`, 170 `CLRB` and 89 `BICB3` are gone; MACRO's images of
      them are poc's. The gate passed on atla, cymoril, artos and
      alerik (568 fixtures each, Stage 1 = Stage 2; `vax-tasks-terminal`'s
      known flake on atla passed when rerun). On the guest
      (2026-12-07), V1 with G against V1 from `9c255271`, CPU in
      seconds, two runs each: poc compiling itself 117.6 and 118.2
      against 128.9 and 128.8 (-8.5%), the 400-function program 21.2
      and 20.9 against 22.1 and 22.3 (-4.5%), the 1000-function one
      61.7 and 62.6 against 62.0 and 62.0 (no change); poc's peak
      virtual memory compiling itself 26,254 pages against 27,265
      (-3.7%).
    - H: a local that is surely assigned before it is read is not
      cleared on entry. Every local starts at zero (Phase 11 D16), and
      the prologue clears the whole frame: `MarkCandidate` begins with
      seven `CLRQ`s, 56 bytes, on every call, though each of its locals
      is assigned before use. A definite-assignment pass over the body
      (straight-line assignment before any read, on every path) lets
      the prologue skip those; a local read before it is surely
      assigned, any whose address is taken (`SYSTEM.ADR`, a `VAR`
      actual), a pointer or a record or array the collector or a
      field's initializer expects zeroed, and every local of a
      procedure with a nested one keep the clearing. The rule a
      program sees is unchanged. LLVM already removes such stores
      (probe, 2026-12-06): at `-opt 1` and up a scalar's and a record's
      zeroing is gone, an array filled by a loop keeps its `memset` at
      `-opt 1` (at `-opt 2` it went only with the loop unrolled), and at
      `-opt 0`, 32-bit x86's default, every store stays. Decided (the
      user, 2026-12-06): H is done in the VAX back end only.
      Done on the branch `vax-definite` (2026-12-07; merged into `main`
      as `98278eea` and pushed; rackhir and sadric, arm64, passed
      it): `DefiniteAssignment` runs over each
      body, variable initializers first, for up to 32 scalar,
      non-pointer locals of a procedure with no nested one; `SYSTEM.GET`
      assigns, no path goes on after `HALT`, and a bare actual of a
      `VAR` or read-only formal or of an unknown call takes the address.
      The prologue clears the rest, the temporaries and the padding as
      ranges (`MOVC5` over 64 bytes, else `CLRQ`/`CLRL`), found in place
      with no allocation; a call's name is looked up only when an actual
      is a candidate's bare name or the call may be `HALT`. New fixture
      `llvm-locals-start-zero`, in the guest suite under `-O2` and
      `-OC`. In the 72 changed expected `.mar` files, reviewed by the
      user, 646 `CLRQ`, 303 `CLRL` and 39 `MOVC5` became 69, 61 and 24;
      MACRO's images of them are poc's. The gate passed on atla,
      cymoril, artos and alerik (569 fixtures each). On the guest
      (2026-12-07), V1 with H against V1 with G, CPU in seconds, two
      runs each: poc compiling itself 116.9 and 117.5 against 117.6 and
      118.2 (-0.6%, though compiling H's larger source), the
      400-function program 21.6 and 20.1 against 21.2 and 20.9 (no
      change), the 1000-function one 58.7 and 58.4 against 61.7 and
      62.6 (-6.0%); poc's peak virtual memory compiling itself 27,494
      pages against 26,254 (+4.7%; a first version, which allocated
      each procedure's ranges and looked up every call, took 119.8 and
      119.0 s and 26,989 pages). Both V1s compiling the same source,
      G's, alternately: H 114.1 and 116.0 against G's 118.3 and 117.0
      (-2.2%), peak virtual memory 26,688 pages against 26,254 (+1.7%;
      the peak working set and the page faults hardly moved), so most of
      the +4.7% was H's larger source.

    One candidate in the LLVM back end (added with the user,
    2026-12-07):
    - I: what a module does not export gets LLVM's `internal` linkage.
      Now every procedure is a plain `define` (`EmitProcSignature`) and
      every module variable a plain `global`, so each is a global
      symbol of its object, where the VAX back end already makes a
      private procedure a local label and a private variable a local
      symbol. With `internal`, LLVM may inline a private procedure
      into its callers and drop it, change its calling convention,
      and drop a variable it can see is never read; in a `-fPIC`
      object a call to it needs no PLT and cannot be interposed; and
      the symbol tables and dynamic symbols of a shared library
      shrink. Must stay global: a hidden type-bound procedure (an
      extending module's type descriptor refers to it,
      `llvm-type-descriptors-hidden-members-ir`), anything a module's
      C part names (`GarbageCollectedHeap.c` calls the private
      `GarbageCollectedHeap.AllocateFrom` by its name), so either
      every symbol of a module with a C part stays global or only the
      names its C part uses (perhaps `hidden` visibility rather than
      `internal` there), and whatever the module table, the `-key`
      and `-target` symbols, `_init` and the debugger need by name.
      Check what `gdb` and `lldb` show for an internal procedure (the
      `llvm-debug-info` fixture), and the size and speed of poc
      itself and of the libraries, at `-opt 0` and 2.
      Done on the branch `llvm-internal` (2026-12-07; merged into
      `main` as `13aa6620` and pushed; rackhir and sadric, arm64,
      passed it): a procedure, nested ones included, and a module
      variable that is not exported are `define internal` and
      `internal global`. A type-bound procedure stays
      global even when hidden, and a module with a C or C++ part
      (`LLVMToolchainDriver.CompanionSource`) keeps every symbol global,
      the simpler of the two choices above; exported names, `_init`
      and the `-key` and `-target` symbols are unchanged. `gdb` and
      `lldb` show an internal procedure as before. In the 18 changed
      expected files, reviewed by the user, 33 procedures and 185
      variables became internal and nothing else changed. The gate
      passed on atla, cymoril, artos and alerik (569 fixtures each; on
      atla `vax-tasks-terminal`'s timing flake, which passed on a
      rerun). On atla, against `738301bc`, each Stage 2 compiling the
      same source, pinned to the P-cores: built at `-opt 2`, poc's text
      is 7.9% smaller (2,894,699 bytes to 2,665,859) with 758 fewer
      symbols, the private procedures LLVM inlined, and it takes 1.3%
      fewer instructions (15.410 G to 15.204 G; its CPU time and the
      whole build's, mostly clang's, did not move); `poc-rtl`'s shared
      object has 11.5% less text and 790 exported symbols instead of
      978, its archive 9.3% less text; at `-opt 0` poc is unchanged but
      for its symbols, 1,360 global instead of 3,108. A gain in size
      more than in speed.

    Planned next (the user, 2026-12-06), after the hash caches (done),
    A, B and D (done), and C (done): the run-wide interface cache (the "later, deeper"
    candidate above; done), then G (done), then H (done), then I
    (done), then E (done), then F (done).

## Open design questions

None at present.

Decided, with the full reasoning in `doc/developer/design-decisions.md` under the
same names:

- No `ASSERT` (decided 2026-09-25: `doc/research/assert-survey.md`)
- Open array dimension limit
- External procedure declaration syntax
- `-OC`-equivalent elementary-type-size model
- Type guards in designators — two separate gaps
- Predeclared "functions" in constant expressions — really two separate gaps, not one
- Constant arithmetic doesn't re-derive its result's minimal type from the computed value
- Declaration order: voc relaxes CONST/TYPE/VAR *section* order, never reference order
- `SYSTEM.ADDRESS` stays signed (decided 2026-10-08, with the unsigned
  types of Phase 19 candidate 5)
- poc on VAX/VMS has no LLVM back end (decided 2026-10-15, Phase 17
  step 7)
- The lowest 32-bit x86 CPU (decided 2026-11-18:
  `doc/developer/32-bit-x86-cpu.md`)

## Critical files

- `AGENTS.md` — spec/toolchain context this plan builds on.
- `src/front/Types.Mod` — houses the Appendix A predicates; the semantic
  crux of the whole front end (Phases 3–6).
- `src/front/SemanticActions.Mod` — parser-action/type-check layer
  (Phases 2–7).
- `src/front/ModuleInterface.Mod` — module interface mechanism (Phase 7),
  shared by both eventual backends and by self-hosted poc.
- `test/testenv.sh`, `test/testresult.sh` — golden-file harness (Phase 0),
  reused/extended through every later phase.

## Verification approach

- **Per-phase**: ASSERT-based `.mod` fixtures, generalized from voc's
  `src/test/confidence` layout (one directory per feature area, a `.mod`
  source, a `test.sh`, a golden `expected` file), diffed via
  `testresult.sh`. Favor lifting the report's own inline examples directly
  as fixtures — nearly every construct in `Oberon2.pdf` has a canonical
  example already.
- **Cross-checking**: where practical, compile the same source with `voc`
  and compare behavior/output to poc, using voc as a semantics oracle.
- **Phase 6 exit gate**: explicit checklist against all eight Appendix A
  definitions before moving on.
- **Phase 8/9**: fixtures promoted from type-check-only to actually
  compile+link+run+diff, on both 32-bit and 64-bit LLVM targets.
- **Phase 10 self-hosting**: Stage 1 vs. Stage 2 output diff as the
  fixed-point proof; full conformance suite must pass under Stage 1 before
  voc is retired from the day-to-day build loop.
- **Phase 11**: every open design question and `000-todo.org` item with a verdict, `make test` clean at both word sizes on Linux and a BSD, and the Stage 1/Stage 2 fixed point still exact after the front-end and backend changes.
- **Phase 12**: the option triage, library design and module inventory
  written down and verified against voc's own sources; then the whole-
  matrix gate (both library kinds, both word sizes, Linux and a BSD).
- **Phase 14**: `semantic-`, `module-` and `llvm-` fixtures for literals
  and structured constants, accepted and rejected, and the usual gate
  with the Stage 1/2 fixed point.
- **Phase 15**: manual review only (no automated run), explicitly bounded
  in scope as described above.
- **Phase 16**: fixtures run on a real or SIMH-hosted VAX/VMS 5.5-2
  guest; exit gate is the bootstrap fixed point there (V1's `.mar` for
  poc's own source identical to what poc itself produces on VMS).
- **Phase 17**: fixtures on the guest, the AST fixtures repeated, and the
  Phase 16 suite still clean.
- **Phase 18**: the direct-object bootstrap fixed point on the guest, with
  no `MACRO` in the build, and every earlier VAX fixture identical whether
  built through `.mar` or directly.
