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

1. **Slices of one-dimensional arrays** (`000-todo.org`). Surveyed
   2026-12-13 (`doc/research/slices-survey.md`): no Oberon slices an
   ordinary array (Active Oberon's ranges are on its math arrays only);
   Modula-3's `SUBARRAY`, Ada's slices and Free Pascal's open-array
   actuals are views, not copies, and need equal lengths where a slice is
   a target. Its section 6 proposes S1-S9: `a[lo..hi]`, inclusive, open
   ends; a writable-if-the-base-is view typed `ARRAY OF T`, from 0;
   wherever an open array may go and as a target of equal length; overlap
   as through a copy (the VAX's forward `MOVC3` pieces must go backward);
   bounds always checked, an empty slice allowed; the first dimension
   only. **Adopted 2026-12-13** with the user, S1-S9 whole. S1:
   `a[lo..hi]`, inclusive, `a[lo..]` and `a[..hi]`, no step or `*`, a
   range only as the last element of an index list. S2: a view of type
   `ARRAY OF T` (inner dimensions kept), indexed from 0, length `hi - lo
   + 1`, writable if `a` is; no slice variables; `LEN` constant when the
   bounds are. S3: wherever an open-array designator may go (value,
   `VAR`, `x-`, `["C"]` and `["VMS"]` actuals, `LEN`, indexing, an A21
   source, `COPY`'s source and destination, `+` and `++` operands and
   targets) and as an assignment target. S4: a target slice needs a
   source of equal length (trap 9; a compile-time error when both are
   constant), except a string source, which follows C4 (fits with its
   0X, the rest untouched). S5: overlap as through a copy; the VAX's
   `MoveCounted` moves backward when the destination starts after the
   source (or calls `POC_MOVE`); two slices of one array as `VAR` actuals
   are allowed. S6: `0 <= lo`, `hi < LEN(a)`, `lo <= hi + 1`, always
   checked, trap 2; an empty slice allowed, constant bounds with `hi < lo
   - 1` an error; a fixture with a zero-length open array wherever one is
   taken. S7: the first dimension of the indexed array only; `p[lo..hi]`
   dereferences. S8: a slice of a string constant is a read-only view,
   not folded. S9: `-strict` rejects it; no `.sym` change. Not
   implemented.
2. *voc's read-only parameters, `x-`*, were candidate 2 here until
   2026-10-05, when they were adopted and moved to "Ongoing language
   enhancements", to be done now.
3. **The terminator-based `ARRAY OF CHAR` assignment rule** (`000-todo.org`;
   decided against in Phase 11 A21, to reconsider). Surveyed 2026-12-13
   (`doc/research/terminator-assignment-survey.md`): Component Pascal
   applies it only to strings, a character array becoming one only through
   `a$`; Oberon+ and OfrontPlus's Oberon-07 mode apply it to every `CHAR`
   array, voc, OBNC and poc never; the two rules differ on programs poc
   takes today (the bytes after the 0X, an unterminated source), and
   candidate 8's `v := s + ""` is already the rule. Its section 6 proposes
   T1-T7: A21 unchanged for a bare array, and a string (constant or `+`
   result) into any `CHAR` array, open and slices included, trapping 9
   as C4. `COPY` already is the rule but truncates instead of trapping
   (point 4.6). Component Pascal's `a$` is out, a legal VMS identifier
   (the user, 2026-12-13); a predeclared `STR(a)` is T2, and the
   recommended T2' adds no expression, a checked copy being `v := s +
   ""`; undecided.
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
8. **Concatenation operators `+` and `++`** (`000-todo.org`; added
   2026-12-03 as `++` and `+++`; the symbols changed with the user
   2026-12-13): `+` concatenates strings (arrays of characters, string
   and character constants), each piece stopping at its 0X (an
   array without one read to its end, as `COPY` does) and the result
   always 0X-terminated; `++` concatenates arrays, always copying each
   whole, arrays of characters included.
   **Symbols.** `+` on strings is Component Pascal's, Pascal's and ISO
   Modula-2's (for constants), and is an error on arrays of characters
   now, so nothing changes meaning; `++` is Haskell's, Erlang's and
   Elixir's list append. A run of `+` is free: Oberon-2 allows a sign only
   at the start of a SimpleExpression, so `++` never occurs in a valid
   program today. `+++` was dropped as too easy to misread beside `++`.
   Ruled out: Component Pascal's `a$` (`$` is an identifier character in
   poc, A25), `||` (ambiguous with an empty `CASE` arm: `x := a || 2:`),
   `&`/`&&` (AND). The cost: `+` on arrays can never mean element-wise
   addition.
   **Tiers**, each building on the one before:
   (a) *Constant folding*: `CONST banner = "poc " + version + 0AX;`, and
   `++` on structured constants (`Vector{1, 2} ++ Vector{3}`). Lexer,
   Parser (one more AddOperator), SemanticActions, ConstantEvaluator;
   the result is an ordinary string or structured constant, so the
   `.sym` file and both back ends are unchanged. About a day.
   (b) *Right side of an assignment*: `s := a + b + c`, `s := s + t`,
   `v := x ++ y`. Each operand copied straight into the destination
   (LLVM loops or `memcpy`; the VAX's `LOCC` and `MOVC3`, within R0-R5),
   through a temporary only when the destination may overlap an operand
   after the first. A few days per back end.
   (c) *A general expression*: `Out.String(a + b)`, a comparison operand,
   a value or `x-` `ARRAY OF CHAR` actual, a `COPY` source. A temporary
   of the static maximum length in the entry block when every operand is
   fixed, a heap one when an operand is open, so it does not wait for
   candidate 6. A week or two over both back ends.
   **Adopted 2026-12-13** with the user: the proposal C1-C7 of
   `doc/research/concatenation-survey.md`, section 6 (the dialect survey,
   same day). C1: `+` for strings, `++` for arrays. C2: `+` takes string
   constants, character constants and any `CHAR` array, fixed or open,
   read to its first 0X (to its end without one, as `COPY`); no `CHAR`
   variables at first; the result is a string, not an array (no `++`
   operand, no variable, `LEN` of it an error at first). C3: all three
   tiers, built in order, with BlackBox's temporaries as in (c). C4: a
   result too long for its destination traps 9, as an open-array
   assignment; `COPY(a + b, s)` truncates; an all-constant one too long
   for a fixed destination is a compile-time error. C5: BlackBox's
   aliasing rule, in place unless the destination may overlap an
   operand after the first, then through a temporary; nothing refused
   (`s := s + t` is in place). C6: `++` takes two arrays, fixed or open,
   of the same element type, joined along the first dimension; `ARRAY
   m+n OF T` when both are fixed, under A21 unchanged (compile-time
   error, or trap 9 from an open source), a run-time length otherwise,
   with C3's temporaries; no string constants and no single elements as
   operands at first; `++` on structured constants folds. C7: `-strict`
   rejects both; no `.sym` change. Slices (candidate 1, adopted the same
   day) are `+` and `++` operands and targets (S3), and S5 is C5's
   address-range test. Still open: how it meets candidate 3 (whether a
   character array's 0X matters). Not implemented.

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
- 0.18.0, 2026-12-08
- 0.19.0, 2026-12-08
- 0.20.0, 2026-12-12
- 0.21.0, 2026-12-16
- 0.22.0, 2026-12-22
- 0.23.0, 2026-12-23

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

47. `VT100.ResetBold` is SGR 21, not "bold off" [fixed]:
    `doc/history/ongoing-work.md`.

48. `SIZE` of a record with a field of an undeclared type stops poc with
    a floating point exception [fixed]: `doc/history/ongoing-work.md`.

49. A record that holds an extension of itself with no pointer between
    is accepted, and a constant of it overflows poc's stack [fixed]:
    `doc/history/ongoing-work.md`.

50. A real constant with an empty scale factor is accepted [fixed]:
    `doc/history/ongoing-work.md`.

51. `llvm-coroutines-traps` (case 6) and `llvm-tasks-traps` (case 13)
    fail at `-opt 2` on 32-bit x86 [fixed]: `doc/history/ongoing-work.md`.

52. The OpenBSD and pkgsrc PLISTs did not list `FileNames`' `.sym`,
    `.owner` and VAX `.mar` files (library item 9), so the 0.21.0 release's
    NetBSD packages failed `stage-install`, and OpenBSD's `update-plist`
    put the VAX ones in `PLIST-main` (found making 0.21.0's packages,
    2026-12-16) [fixed]: the four PLISTs were fixed with 0.21.0's
    record, and `tools/check-packing-lists`, run by `make check-install`
    (`peaseblossom`'s two lists) and `check-install-vax` (all four),
    compares them both ways with what was installed, OpenBSD's
    directories too, so a new runtime module missing from them fails
    there (`doc/developer/DEVELOPER.md`, section 6).

53. Two legal values of a structured type are refused, at compile time,
    with "cannot lower this yet" (found 2026-12-22 with implementation
    enhancement 30) [fixed]:
    - a. **A named string constant passed to a value or `x-` parameter
      that is an `ARRAY n OF CHAR` of 16 bytes or less**: `P(named)`,
      "named STRING CONST in a scalar position". LLVM only. The literal,
      `P("abc")`, and the assignment `s := named` are taken. Before
      enhancement 30 a larger array was refused too, for literals as well
      once long; one is now passed by address and works.
    - b. **A guarded `VAR` record parameter used as a record value**: with
      `VAR r: R`, `x := r(E)` and `Q(r(E))`, "type guard on a VAR record
      parameter used as a value" (VAX: "a guarded VAR record parameter as
      a value"). Both back ends, any size, but that enhancement 30 made
      the LLVM one take it as the actual of a parameter over 16 bytes.
      `WITH r: E DO x := r; Q(r) END` works.
    - **Fixed 2026-12-22.** LLVM: a small array's string is loaded from
      its padded constant (`EvaluateCallArg`), and a guarded record's
      address, once its tag has passed the guard, serves for a value, a
      copy and a `VAR` argument alike (`GuardedRecordAddress`). The VAX:
      `Designator` gives `Guard` the parameter's own tag, as
      `AddressInto` did for a `VAR` argument. A guard on a `VAR` argument
      that fails now traps, on LLVM, at the guard and not at the call, as
      on the VAX.
    - Fixtures `llvm-structured-values`, under both size models and at
      `-opt 2`, with failing guards, and `vax-structured-values`, the same
      programs compiled for the VAX; they passed on the guest, built both
      ways, and are in `test/vax-suite.list`.

54. `tools/vax-do` stops with "invalid or incomplete multibyte or wide
    character" when what the procedure writes to the terminal, past
    `/OUTPUT`, has a byte that is not UTF-8 [open] (found 2026-12-24 by
    item 34's probe): expect decodes the telnet session in the host's
    locale, and MMK's copyright line has a Latin-1 copyright sign. The
    procedure's log is then not brought back. Until it is fixed,
    `LC_ALL=en_US.iso88591` before `tools/vax-do` works. The fix is
    probably to have the telnet session read as iso8859-1 whatever the
    locale, in the expect scripts, `tools/vax-run`'s and
    `tools/vax-assemble`'s too if they need it.

55. For `vax-dec-vms`, `-o` in a directory that does not exist stops poc
    with the runtime's "file not created: .../bin/Sums.com" (or, built
    by voc, "no such directory") and status 99, not a message of poc's
    and status 1 [open] (found 2026-12-25 while writing item 34's
    guide; in 0.23.0 too): `Files.Register` in
    `VaxToolchainDriver.WriteBuildProcedure` ends the program. For LLVM
    the linker says so and poc fails with 1. `-output-dir` makes its
    directory; whether `-o` should is to be decided with the fix.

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

9.  Listing a directory's files in `Directories`, on Unix as on VMS [done].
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

    Widened by the user, 2026-12-15, to taking apart and composing path
    names for Unix, Windows and VMS. The survey and the design are
    `doc/research/file-name-operations-survey.md` (3.8, 3.9, section 5);
    decided that day (its 5.6, 7-14):
    - First the module `FileNames`, pure Oberon in a new `rtl/common`
      shared by `rtl/llvm`, `rtl/vax` and `rtl/voc`: the syntaxes
      `unix`, `windows` and `vms`, every procedure for each on every
      host (no Windows runtime: `Directories.syntax` stays `unix` or
      `vms`). `Split` into node, device, directory, name, extension
      and version spans; the parts, the questions, `Merge` (on Windows a
      relative name on the defaults' drive is appended: `C:b` with
      `C:\a\` gives `C:\a\b`), `MakePath`, `Compose`,
      `ReplaceExtension`, `SubDirectory`, `DirectoryFile`/`AsDirectory`,
      `ParentDirectory`, `RelativeName` (survey 5.2, 5.3). One fixture
      tests all three syntaxes on the four hosts. Built 2026-12-15 on
      the `filenames` branch: `rtl/common/FileNames.Mod`, in `poc-rtl`
      and `POCRTL`; fixture `llvm-file-names`, also in the VAX suite.
    - Then `Directories` gains `syntax`, the host forms and `FullName`,
      and `src/` moves to them (survey 5.5, steps 2-3). Step 2 built
      2026-12-16 on the `directories` branch: every `FileNames`
      procedure in its host form in all three `Directories`, `MakePath`
      a function and `MakeSubdirectory` the function `SubDirectory`
      (incompatible: the release notes must say so; opp's
      `OppHost.Mod` calls `MakePath` as a statement), `src/` on them.
      Step 3 built 2026-12-16 on the `fullname` branch:
      `DefaultDirectory` and `FullName` (Unix `realpath` or a lexical
      join, VMS `$PARSE` with `NAM$M_NOCONCEAL`), and VMS
      `SubDirectory`/`DirectoryFile` completing a name by `FullName`
      instead of `GetEnv` (incompatible as well: a bare `DUA1:` is now
      its default directory, not `DUA1:[000000]`).
    - Then the listing (survey 5.7): `OpenListing` (on VMS the newest
      version of each file, as `name.type`) and
      `OpenListingAllVersions` (every version, `name.type;n`),
      `NextEntry` giving each entry's name and kind (`regular`,
      `directory`, `link`, `other`), `ListingFailed`, `CloseListing`;
      no `.` or `..`; the system's order. `opendir`/`readdir` on Unix,
      `LIB$FIND_FILE` on VMS, voc's own C procedures in `rtl/voc`.
      `NextFile` stays. Then `Poc.ModuleNameIgnoringCase` and
      `Libraries.OtherTargets` drop the shell. Step 4 built 2026-12-16
      on the `listing` branch (the user's choices that day): an open
      fails on a name that is no directory, an empty one opens and
      gives no entry; on VMS `dir` is a directory spec, a directory
      file (`LIB.DIR`) or `""`, a bare `LIB` or `SYS$LOGIN` refused; a
      listing opened again is closed first, and a zeroed one is
      closed. `ModuleNameIgnoringCase` (still Unix only) and
      `OtherTargets` (on Unix; still `""` on VMS) list directories with
      it, so `-verbose -verbose` no longer shows their shell commands.
      Fixtures `llvm-directory-listing` and `vax-directory-listing`.
      Merged into `main` as `e9bf0e8a` and passed on rackhir, 2026-12-16;
      item 9 is done.

10. `Out.Hex` as voc 5.4.3's, and `HexDigits` [done]:
    `doc/history/ongoing-work.md`.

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

21. Compiling faster, most of all on VAX/VMS [done]:
    `doc/history/ongoing-work.md`.

22. Better VAX code, and the VAX collector's starting size (moved
    2026-12-08 from item 21, its steps 4 and 5, when 21 closed; 21's
    record in `doc/history/ongoing-work.md` has the profiles and the
    figures). Not started.
    1. **Better VAX code from `VaxCodeGenerator`.** It keeps every
       variable in memory and uses R0-R5 only within one expression;
       with 0.17.0 poc's benchmark program ran 2.1× slower than VAX C's
       on the guest (`doc/developer/performance-comparisons.md`), and
       poc is itself such a program. Keeping a procedure's most-used
       locals in R6-R11 first. Needs a design first; speeds up every
       program poc builds for the VAX too.
    2. **The collector's starting size on VMS.** Its growth is done
       (21's candidate F: the block area grows to twice the live data).
       First count the collections and the time they take with a V1
       that prints `GarbageCollectedHeap.CollectionCount()`, then weigh
       a bigger starting heap for poc itself against 0.9.0's memory
       results (`doc/developer/vms-memory-results.md`).
    3. **`-vax-macro32`'s memory.** Before item 21 the 400-function
       program took 133 s and 63,072 pages that way against the object
       way's 95 s and 26,570. Measure it again on the guest, after 21's
       changes to what the back end keeps, before deciding whether it
       needs work.

23. Libraries that `-lto` can optimize into, as fat LTO objects (the
    user asked how, 2026-12-09). Not started.
    - **Now.** An ordinary library's archive is native code: an `-lto`
      program links it as it is, so LLVM neither inlines nor removes
      anything of it, and poc-rtl, which the packages build natively,
      is the same. `poc -lto -library` (Phase 12 step 2g) makes an
      archive of bitcode only, with `lto` in its manifest, which forces
      every link of the archive to `-flto`; bitcode from a newer clang
      cannot be read by an older one; and no object is reused, since
      `nm` cannot read bitcode on the BSDs. A library is installed once
      per target and size model, so its user must choose one kind.
    - **Proposed.** Compile a library's modules and C parts with
      `-flto -ffat-lto-objects` (clang 17 and later; Fedora has 22, the
      BSDs 19 and 21, sadric 19), so that each object carries native
      code and, in its `.llvm.lto` section, bitcode. A plain link uses
      the native code, an `-flto` link the bitcode. The manifest says
      so (a new word, say `fat-lto`, which unlike `lto` does not set
      `ltoLink`), and an `-lto` link where the linker is lld (FreeBSD,
      OpenBSD, and NetBSD, whose `-lto` already links with lld) adds
      `-Wl,--fat-lto-objects`; GNU ld on Linux needs nothing.
    - **Tried (2026-12-09)**, with a C function in an archive of one
      fat object and a program calling it: a plain link ran the native
      code everywhere. On atla (clang 22.1.8, GNU ld 2.46.1 with the
      LLVM plugin) an `-flto` link used the bitcode with no flag: the
      function was inlined and gone from the executable. On alerik
      (FreeBSD amd64) and cymoril (OpenBSD i386), both clang 19.1.7 and
      lld, an `-flto` link used the native code (the function stayed)
      until `-Wl,--fat-lto-objects` was given, and then inlined it.
    - **To decide.** Whether fat objects are made by an option of
      `-library` or by `-library -lto` in place of today's bitcode-only
      archive; whether poc-rtl is built fat, so that `-lto` programs
      inline `Out`'s and the heap's calls; and whether a fat object's
      object reuse works (it is ordinary ELF with a native symbol
      table, which `nm` read on atla). Costs: objects about twice the
      size and library builds slower, each module compiled both ways.
      Unchanged: a shared library is native, so a `-shared-libraries`
      link gets no LTO across it, and 32-bit NetBSD still ignores
      `-lto`.
    - **Not chosen.** Installing each module's `.ll` beside its `.sym`
      for `-lto` to compile in place of the archive (poc already takes
      a module given as its `.sym` and `.ll`): it compiles the library
      again for every program, and does not cover a library's C parts
      or its object files.

24. poc on Windows through MSYS2 (the user asked how hard, 2026-12-09).
    Proposed; not started, and nothing tried on Windows yet.
    - **Which environment.** Two, each with its own clang (checked
      2026-12-09 at packages.msys2.org and in `msys2/MSYS2-packages`):
      - *MSYS* (Cygwin underneath: POSIX, LP64). Its `msys` repository
        has `clang` and `lld` 23.1.6 (built 2026-12-03; `clang` depends
        on `gcc`), defaulting to `x86_64-pc-windows-cygnus`, and an
        `llvm22`/`clang22` 22.1.8. `sh`, `sigaction`, `mmap`, `poll` and
        `/tmp` are there, and `long` is 64 bits, so the driver's shell
        commands, the LLP64 audit and most of the runtime's C parts
        stay as they are. But its programs need `msys-2.0.dll` (MSYS2
        means the environment for its own tools, not for programs given
        to others), and still are PE/COFF with the Win64 calling
        convention, which Cygwin's x86-64 uses.
      - *UCRT64 or CLANG64* (native Windows: PE/COFF, LLP64), with the
        triple `x86_64-w64-windows-gnu`, MSYS2's bash and make only to
        build. Programs stand alone; every point below applies.
      Stage 0 is not a blocker either way: voc's `ReadMe.md` lists
      Windows (native and Cygwin, `doc/Installation.md` for MinGW), and
      a release tarball's `seed/` needs no voc.
    - **Unchanged.** The front end, the checker and the LLVM IR
      generator: every `.ll` sets its own datalayout and triple, and the
      collector's roots are the module table and `main`'s stack base
      (`argv`'s address, `Modules.MainStackFrame`), not ELF segments.
    - **The toolchain driver** (`LLVMToolchainDriver.Mod`,
      `Libraries.Mod`; about 26 places): `/tmp/poc-*` scratch files;
      `-fPIC`, `-z origin` and `-rpath,$ORIGIN` (Windows finds a DLL
      beside the `.exe` or on `PATH`); `lib<name>.so` becomes a `.dll`
      and an import library; `.exe` names; and commands written for
      `sh` (`readlink` loops, `2>/dev/null`, `'...'` quoting), where
      `system()` there runs `cmd.exe`.
    - **LLP64.** C `long` is 32 bits on Win64: every `["C"]`
      declaration that gives a `long` or `off_t` as `LONGINT` under
      `-OC` (`ftell`, `fseek`, some of `Platform`'s) must be audited.
    - **The Win64 calling convention** in hand-written code:
      `Coroutines.c`'s `switch` (`rdi`, `rsi` and `xmm6`-`xmm15` are
      callee-saved, arguments in `rcx`/`rdx`, 32 bytes of shadow space;
      `.type` and `.size` are ELF only) and the stack limits in the
      thread information block, updated on a switch or stack probes
      fault; the collector's register spill checked against Win64's
      callee-saved set.
    - **The runtime's C parts** (`rtl/llvm/*.c`): `Coroutines`' stacks
      by `VirtualAlloc`/`VirtualProtect` in place of `mmap`/`mprotect`;
      `TaskWaiting`'s `poll` and self-pipe (Windows' `poll` is sockets
      only) by something like `WaitForMultipleObjects`; `Platform`'s
      `sigaction` by the CRT's `signal()`, without `SA_RESTART`;
      `GarbageCollectedHeap.c`'s `dl_iterate_phdr` by
      `GetModuleHandleEx`; `Modules.BinaryDir` by `GetModuleFileName`;
      files opened with `O_BINARY`.
    - **Traps.** A zero divisor is a structured exception the CRT
      turns into `SIGFPE`, so the documented behavior can stay; the
      exit statuses, `atexit` finalizers and `-trap-location`'s
      `addr2line` form need checking on PE.
    - **Size.** A self-hosting poc on UCRT64 or CLANG64 with static
      libraries only (`-no-shared-library`) and without `Coroutines`
      and `Tasks`: about one BSD port plus the LLP64 audit. Parity
      (DLL libraries, Win64 coroutines, `Tasks`' idle wait, packages,
      a Windows host in the gate) is phase-sized. On MSYS, less: the
      ELF-only parts (`-rpath`, `.so`, `.type`/`.size`,
      `dl_iterate_phdr`), the coroutine switch's Win64 convention, and
      checking Cygwin's `poll` on pipes and consoles.
    - **First step.** Install MSYS2 in a VM and try Stage 1 from a seed
      tarball with `-no-shared-library`, in the MSYS environment first
      (fewest changes), then UCRT64, to see what breaks first.
    - **To decide.** Whether to do it at all; MSYS, UCRT64 or CLANG64
      (MSYS is cheaper; the others make programs that run without
      MSYS2); whether a Windows host joins the gate or runs separately,
      as rackhir does.

25. `poc -check -index`, a name index for pocls (the user, 2026-12-11;
    pocls's `PLAN.md`, phase B, where it was designed). pocls, a
    language server for Oberon-2 that runs poc, needs to know what each
    name refers to and where each procedure ends; poc records neither.
    Done on the `pocls` branch, in its own worktree, and merged into
    `main` on 2026-12-11 (steps 1 to 4 and 2b).
    - **Step 1, declarations, uses and ranges** (done on the branch,
      merged). Two hooks, `SymbolTable.recordInsert` and
      `SemanticActions.recordUse`, NIL but under `-index`, are set by
      `src/driver/llvm/NameIndex.Mod`, which writes the index after the
      check (reference-guide.md, section 8, "The name index"), leaving
      out what they are called with while an import's `.sym` is checked
      (`SemanticActions.importDepth`): only the module named is indexed.
      (Saving the hooks in `ResolveImport`'s frame instead cost 0.8 MB in
      `poc-memory.sh`'s compile of `Poc.Mod`: the collector, scanning
      the deeper frames, kept more.)
      `src/driver/no-llvm/NameIndex.Mod` leaves `-index` out of poc for
      VAX/VMS, which pocls does not run on. Fixture
      `test/conformance/poc-index`. Without `-index` a check costs one
      test of each hook at each declaration and lookup.
    - **Step 2, fields and type-bound procedures** (done on the branch,
      merged): a field's and a type-bound procedure's
      declaration, with the path of its record (`RecordTypeDesc.initPath`),
      each use of one (`x.f`, `x.P()`, `x.P^`, a record literal's field)
      by its declaration or, imported, `M.record.name`, the receiver's
      type name as a use, and a type-bound procedure's forward
      declaration as a use of its body. A third hook,
      `SemanticActions.recordMember`, called from the selector's check,
      `PopulateRecordFields`, `ResolveProcDecl` and the record literal's
      check. The gate passed on atla, cymoril, artos and alerik
      (2026-12-11). On the VAX/VMS guest (2026-12-11), main (352161ea)
      against the branch, alternated A B B A A B, CPU time: poc compiling
      itself 126.9, 115.4 and 149.2 s before, 128.0, 115.9 and 138.4 s
      after; the 400-function module 19.2, 17.7 and 24.1 s before, 19.8,
      18.7 and 20.6 s after (the guest's load moves single runs more than
      the change). Virtual peak compiling poc was 28,492 pages before and
      28,685 after, every run; for the 400-function module 20,282 before
      and 24,067 after, every run. That step is not data the branch keeps:
      with `POC_MEMORY_CENSUS` set, A B A B, the peaks were 20,795 and
      20,801 pages, the heap 7,172,568 bytes for both, the live data at
      "every module checked" the same (2,900,160 bytes), and at the end the
      branch had less (1,158,400 against 1,317,216). As in step 1, the
      peak follows when the collections fall.
    - **Step 3, parser recovery** (built on the branch 2026-12-11; the
      gate passed on atla, cymoril, artos and alerik; measured on the
      VAX/VMS guest, below). Before it, a parse error gave no index, since `Check` ran
      `CheckModule` only when `ParseModule` reported nothing, and one
      mistake gave a cascade: in `poc-index`'s `Unparsed.mod`, a `;`
      missing after `VAR a: INTEGER` gave ten messages, because
      `ExpectToken` and `ExpectIdent` always advanced. Now it gives one,
      and an index. As built, in `Parser.Mod`:
      - **a. A token that begins or ends a construct is kept.** On a
        mismatch, `ExpectToken` and `ExpectIdent` report the error and
        skip the token only when it neither ends a construct (`IsStop`:
        `BEGIN`, `END`, `PROCEDURE`, `CONST`, `TYPE`, `VAR`, `IMPORT`,
        `ELSE`, `ELSIF`, `UNTIL`, `|`, end of file) nor begins a statement
        (`BeginsStatement`: a name, `IF`, `CASE`, `WHILE`, `REPEAT`,
        `FOR`, `LOOP`, `WITH`, `EXIT`, `RETURN`). This differs from the
        design, which kept stop tokens only: a missing `THEN` or `;`
        before a name lost the name. And after skipping a stray token,
        `ExpectToken` takes the token it expected if it comes next, so
        `x: INTEGER );` is one mistake, not two. `ParseFactor` and
        `ParseType` report without advancing.
      - **b. Sync points.** `ParseStatementSeq`: after a statement, a
        token that is neither `;`, a stop token nor the start of a
        statement is reported ("expected ';'") and skipped with the rest
        up to a `;` or a stop token (`SkipTo`); one that starts a
        statement is reported and read as one. An IF, CASE, WHILE, FOR,
        LOOP or WITH whose `END` is missing took the block's `END` as its
        own, and the block's name then read as a statement; now, when a
        name followed by `;`, `.` or end of file comes where a statement
        of one of these ended (`EndsWithEnd`, `AtBlockEndName`, which
        peeks one token by copying the `Parser`, as
        `TryParseGuardSelector` does), it reports "expected 'END'" there
        and ends the sequence. `ParseDeclSeq` is one loop now, with the
        section it is in: a token that is not a declaration where one can
        be is reported ("expected a declaration, 'BEGIN' or 'END'") and
        skipped up to and past a `;`, or to a stop token, so text between
        procedures does not end the module. The design put that last in
        `ParseModule`; in `ParseDeclSeq` it works in a procedure's
        declarations too. `SkipTo` always consumes a token unless it is
        at a stop token, so no loop runs forever.
      - **c. One message per mistake**, by a flag, not by place as
        designed: `Report` reports only when `Parser.recovering` is
        FALSE, then sets it; only taking an expected token (`Advance`)
        clears it, skipping (`Skip`) does not. A run of "expected"
        messages while nothing is taken is one message. ORP's
        `ORS.Mark` does it by place; a flag needed no positions kept.
      - **d. The check after a parse error, under `-index` only, and
        silent** (a change from the design, which had the checker report
        nothing about a placeholder: finding every such message would
        have meant reading the front end). `Check` runs `CheckModule`
        after a parse error when `-index` is given, with
        `Diagnostics.silent` set: the checker's errors and notes are
        counted, as its own tests of `errorCount` need, but not printed,
        and `Check` puts the count back to the parse errors'. Without
        `-index` poc stops after a parse error as before. Where the
        parser expected a name and found none it now gives
        `Names.missing` ("?", which no identifier is) in place of NIL,
        and `ParseType`'s placeholder type is named so too: NIL names
        made the checker trap at five places the fuzz test found
        (`ReportQualified`, `SymbolTable`'s "already declared", a field's
        init path, the import of a module with no name, a selector's
        "undeclared field"), and NIL stays "no name" as decided
        (`Names.Mod`). `NameIndex` writes nothing for `Names.missing`.
      - **Tests.** Fixture `parser-recovery`: a missing `;` between
        declarations, between statements and before `BEGIN`, an IF with
        no `END` in a procedure followed by another, a missing `THEN`,
        stray tokens in a declaration and in a statement, and text
        between procedures; one message each, and with `-index` the uses
        after the mistake are indexed. `tools/parse-fuzz` (not in `make
        check`): for each token of the files given (each Nth, with
        `-step`), the token deleted, or a stray `;`, `END` or `)` put
        before it; `poc -check -index` must end with status 0 or 1 within
        a time limit. On every 17th token of the 795 `.mod` files under
        `test/conformance` (2026-12-11), 81,888 runs, 2 failed, both
        bugs of the checker that a module that parses reaches too:
        bugs 48 and 49 under "Ongoing bug fixing", since fixed on main.
        After main was merged, on the 798 files, 82,008 runs, 0 failed
        (2026-12-11). The expected output of four fixtures
        changed, each to fewer messages, its first message the same:
        `parser-reject-bad-type`, `parser-reject-missing-end`,
        `parser-reject-unnamed-end` (`stray-tokens.mod`,
        `byte-order-mark.mod`) and `poc-index` (`Unparsed.mod`, now with
        an index). The design expected three more to change
        (`semantic-reject-call-of-result`,
        `semantic-reject-field-initializers`,
        `semantic-reject-mid-chain-guard-not-type`); they did not.
        `poc.1` and the reference guide say a module that does not parse
        has an index of what parsed.
      - **VAX/VMS.** This is in the front end, so in the VMS image: a
        BOOLEAN in `Parser`, the procedures above, and on the path
        without errors one `EndsWithEnd` test per statement, the rest
        only after a mismatch. Measured on the guest (2026-12-11), the
        branch before step 3 (ea7ccf6a, A) against it (B), A B B A A B:
        `POC.EXE` 2,366 blocks before, 2,371 after (+5, about 2.5 KB).
        CPU for poc compiling itself (BUILDVIAOBJ's arguments, 45 objects
        each run): A 115.6, 153.4, 129.6 s; B 118.3, 124.1, 118.6 s. The
        400-function module: A 18.6, 23.2, 19.8 s; B 19.3, 24.3, 19.0 s.
        The guest's load moves one run more than the change does; the
        medians are no worse after. Virtual peak, every run: 28,938
        pages before and 29,143 after compiling poc (+205), 24,067 and
        24,072 for the 400-function module, 8,874 and 8,878 for hello.
        As in steps 1 and 2 the peak follows when the collections fall.
      - **To decide.** Whether d is for everyone later, once the fuzz
        test has run clean for a while: then `poc -check` would report
        semantic errors after a parse error too, and every one of them
        would have to be worth reading. Until then the check after a
        parse error stays silent.
    - **Also in the merge.** The feature was complete for main with
      steps 1 to 3 and these two, both small:
      - **Step 4, a module's and a record's `END`** in the index, as a
        procedure's is (`range`), for pocls's outline (built on the
        branch 2026-12-11; the gate passed on atla, cymoril, artos and
        alerik; measured on the VAX/VMS guest, below).
        `RecordTypeNodeDesc` and `ModuleNodeDesc` have `endLine` and
        `endColumn`, their `END`, set by the parser only when the `END`
        is there (0 when a parse error left it out). `NameIndex` writes,
        after the procedures' `range` lines, the module's, at its
        `MODULE`, and one at each type, variable or field declared with
        a record written there, `RECORD`, `POINTER TO RECORD` or `ARRAY
        n OF RECORD` (`RecordOf`), to the record's `END`; the index stays
        format 1. Fixture `poc-index`: `Ranges.mod`, and `Unfinished.mod`,
        a record with no `END`; `parser-recovery`'s indexes gain the
        module's range. On the VAX/VMS guest (2026-12-11), the branch
        before it (5b943b09, A) against step 2b (3a21bd40, B, which on
        VMS is step 4: 2b is the LLVM driver's), A B B A A B: `POC.EXE`
        2,374 blocks before, 2,375 after (+1). CPU for poc compiling
        itself (45 objects): A 104.8, 140.7, 123.7 s; B 108.0, 110.8,
        112.2 s. The 400-function module: A 17.21, 21.87, 18.07 s; B
        17.49, 22.72, 17.03 s. Hello: 0.17-0.65 s against 0.35-0.53 s.
        No slower; the guest's load moves single runs more. Virtual
        peak: compiling poc 29,662 pages before, 28,586 after; hello
        8,881 and 8,882; the 400-function module 20,295 before and
        24,075 after (step 3's 24,072), which has no `RECORD`, so the
        step adds only the module node's 8 bytes there. With
        `POC_MEMORY_CENSUS`, A B A B, its peaks were 20,808 and 20,809
        pages, the heap 7,172,602 bytes for both, the live data with
        every module checked 2,044,868 and 2,044,916 bytes (+48), and at
        the end B had less (1,085,696 bytes in 15,524 blocks against
        1,131,184 in 16,871). As in steps 1 to 3, the peak follows when
        the collections fall.
      - **Step 2b, which procedure overrides which**: a type-bound
        procedure's declaration names the one it overrides, as `decl ...
        overrides target`, for pocls to rename a type-bound procedure
        (built on the branch 2026-12-11; the gate passed on atla,
        cymoril, artos and alerik). `NameIndex` finds it when it writes
        the index, as `SemanticActions.CheckOverride` does
        (`Types.FindOverridable` from the receiver's base record, with
        the module's name), so the checker is unchanged: `target` is
        `@L:C` for one declared in the module, `M.record.name` for an
        import's, `-` for an imported record without a path. The index
        is format 2 (`poc-index 2`), so that pocls knows a type-bound
        procedure without `overrides` overrides nothing. `NameIndex` is
        in the LLVM driver only, not in the VAX/VMS image, so there is
        nothing to measure there. Fixture `poc-index`: `Members.mod`
        overrides `Lib`'s `Show`, and a type in a procedure overrides
        `Members`'s own `Size` and `Show`.
    - **Measure** with `tools/bench/poc-memory.sh`, on the host and the
      VAX/VMS guest, that a plain check is no bigger or slower than
      before step 1. On atla (2026-12-11), three runs each, alternated:
      all of poc 16.5-16.6 MB before, 16.4-17.1 MB after; `Poc` alone
      14.5-15.4 MB before, 14.7-14.8 MB after. The gate passed on atla,
      cymoril, artos and alerik. On the VAX/VMS guest (2026-12-11),
      main (352161ea) against the branch (5d7cc63a), alternated: poc
      compiling itself (BUILDVIAOBJ's arguments) took 106.2 s before and
      105.9 s after (medians of three), the 400-function module 16.12 s
      and 16.65 s (the last pair; the guest was busy for the others).
      Virtual peak was 28,492 pages before and 28,985 after, every run.
      Those 493 pages are not data the branch keeps: with
      `POC_MEMORY_CENSUS` set, it had about 3 KB less live data at each of
      the 45 censuses, but its heap grew one step more during the check
      (8,201,596 bytes against 7,819,436), and at the end of the run it
      was 16 KB larger.
      Turning the census on alone moved the peaks to 28,971 and 29,009
      pages. The collector grows to twice the live data at whichever
      collection leaves under a third free, so the peak depends on when
      the collections fall, not on what the branch keeps. On cymoril the
      census of all of poc is the same before and after, but for the
      version string's 9 bytes.

26. The Reference Guide's syntax appendices (the user, 2026-12-14) [done]:
    poc's lexer and grammar as EBNF, with every extension, and railroad
    diagrams. Decided with the user:
    - **One grammar**, `Oberon2.pdf`'s Appendix B merged with poc's
      extensions, in the report's style (one production a line, the `=`
      signs aligned, keywords bare, other terminals quoted). A production
      poc changes is followed by `(* Extension: <section> *)`, naming
      the chapter 3 section, and its diagram draws the added parts in a
      second colour and dashed. The grammar is what poc accepts: no
      error recovery, no `.sym`-only `:= ..`; `-strict` is said in prose.
      A leniency found goes under "Ongoing bug fixing" (bug 50).
    - **Two appendices**: A, "Syntax" (the whole EBNF to copy: tokens,
      then syntax); B, "Syntax diagrams" (each production's EBNF and its
      diagram), generated between markers as chapter 9 is.
    - **The generator is Oberon**, built by poc: `tools/syntax-diagrams`
      (a shell script, `check|update` as `tools/rtl-reference`) and
      `SyntaxDiagrams.Mod`, reading `doc/syntax/{tokens,syntax}.ebnf`.
      The SVGs are committed in `doc/syntax/` so GitHub shows them; the
      fixture `doc-syntax-diagrams` checks they and the appendices are up
      to date. `make doc` embeds them in the HTML and converts them for
      the PDF with `rsvg-convert`.
    - Done 2026-12-14: 49 productions (9 tokens, 40 syntax), each with
      its diagram; after editing an `.ebnf` file, run
      `tools/syntax-diagrams update doc/reference-guide.md doc/syntax
      <scratch dir>` with `build/bin` on `PATH`.

27. poc-rtl optimized on 32-bit x86, but for its real arithmetic (found
    by poroff's Phase 14.2, the user, 2026-12-15) [open]: on 32-bit x86
    poc's default is `-opt 0` (`DefaultOptimizationLevel`), since at
    `-opt 2` LLVM keeps intermediate values in the x87's 80-bit
    registers and real results are no longer IEEE's; and nothing passes
    `-opt` when poc-rtl is built, so the installed runtime is
    unoptimized there. On cymoril (OpenBSD 7.9 i386), in scratch copies
    of the libraries, poc-rtl (e7fd1f17) built with `-opt 2` made poroff
    take 466 ms where it took 687 on six of its corpus's runs (0.68;
    nroff on a long document 137 to 92 ms, troff on another 467 to
    309), its tests passing (it formats its reals itself); pounicode and
    pounix at `-opt 2` made no difference. The proposal: build the
    runtime's modules that do no real arithmetic (the collector, strings,
    files, texts) at `-opt 2` on 32-bit x86, and keep `Math`, `MathL`,
    `Reals`, `RealDigits` and any other that computes with reals at
    `-opt 0`, which needs either a per-module level within one
    `-library` build or the library made in two parts. Which modules
    hold the time (most likely `GarbageCollectedHeap`) is not yet
    measured: there is no profiler for poc's code on i386.
    - **Against the split** (2026-12-15): reals are in 15 of `rtl/llvm`'s
      modules, not 4: `Out`, `Err`, `OutStr`, `In`, `InStr`, `Strings`,
      `Texts`, `FormattedText`, `FormattedOutput`, `FormattedInput` and
      `Files` too (`Files.ReadReal` only moves bytes; `Out.Ten`,
      `FormattedText.RealP` and `Texts`' scanner compute), so `Out` and
      `Texts` would stay at `-opt 0`. poc has no per-file level: an
      option after a file name applies to the whole command
      (`Poc.IsCommand`). And the split speeds up only the runtime: the
      program's own modules, and poc itself, stay at `-opt 0` on i386.
    - **Store and reload instead** (proposed 2026-12-15): make `-opt 2`
      IEEE-correct on x87, as GCC's `-ffloat-store` does. On an x87
      target only, the LLVM backend writes each `REAL`/`LONGREAL`
      arithmetic result and conversion to a volatile stack slot and
      reloads it, so each is rounded to single or double as `-opt 0`'s
      spills round it now; code without reals is optimized as usual.
      Then `DefaultOptimizationLevel` could be 2 on every target, and
      the runtime, programs and poc all gain, with no split library and
      no per-module levels; no other target pays anything, and no SSE2
      is needed (the Pentium II). To be shown, not assumed: comparisons,
      results returned in `st(0)`, arguments, constant folding. The test
      is `check-opt2` passing on cymoril (and yishana); run it first
      without the change, to list what `-opt 2` breaks there now.
    - **Measuring without a profiler**: build the library twice and
      bisect - only `GarbageCollectedHeap` (and its imports) at `-opt 2`,
      then `Strings`, `Files`, `Texts`, and so on - timing poroff's
      corpus each time. The split stays the fallback if store and reload
      fails.
    - **What store and reload should cost** (estimated, not measured,
      2026-12-15): code without reals gets all of `-opt 2` (registers,
      inlining, hoisting; perhaps 1.5-3 times faster than `-opt 0`, the
      usual `-O0` to `-O2` range, and more than poroff's 0.68, which
      optimized only the runtime). Real code keeps only `-opt 0`'s
      round trips of real results and loses its spills of everything
      else, so it should still beat `-opt 0`, but a chain of dependent
      real operations waits on memory at each step (a few cycles on a
      P6), perhaps 1.5-2 times slower than plain `-opt 2` in a tight
      loop; volatile accesses also keep a loop-invariant real
      computation in its loop and an unused one alive. Results are
      rounded where `-opt 0` rounds them now, x87's double rounding
      included, so output does not change; other targets are untouched.
    - **Three measurements** on cymoril: (1) plain `-opt 2`, the ceiling
      (its real results not IEEE's); (2) `-opt 2` with store and reload,
      what poc would give; (3) today's `-opt 0`. Each times poroff's
      corpus, poc compiling itself (Stage 1 on cymoril) and a
      real-heavy benchmark, so the cost on real code is known, not
      guessed.
    - **What `-opt 2` breaks on i386 now** (`check-opt2` on cymoril at
      106fbf40, 2026-12-15, with `llvm-out-extra`, `llvm-math-extra` and
      `llvm-i686-runtime` taken out of `OPT2_SKIP`): 406 passed, 5
      failed, the same in both suites; Stage 1 and Stage 2 built at `-opt
      2` reach a fixed point, so poc itself is right optimized. The real
      results that change are few: `llvm-out-extra` prints
      `9.9999999999999991D+039` for `9.9999999999999979D+039` (the 80-bit
      intermediate before rounding), `llvm-math-extra` gets 0 from
      `MathL.exp(-800)` and `MathL.power(2, -1080)` (subnormal results,
      normal in 80 bits until stored), and `llvm-i686-runtime` fails on
      the same two. Store and reload must make these three pass. The
      other two failures are not reals but bug 51 (fixtures that expect
      a finalizer to run in `Collect`), which `-opt 2` as the default on
      i386 would need fixed too.
    - **SSE2 where the program's machine has it** (proposed
      2026-12-15): what decides is the CPU the program runs on, not the
      one poc runs on; programs and poc-rtl are often built on one
      machine (a package host) and run on another (the Pentium II).
      Proposed: an option naming the target CPU (`-cpu pentium4`, `-cpu
      native`), passed to clang as `-march`; the default stays each
      system's floor (`doc/developer/32-bit-x86-cpu.md`). poc learns
      whether that CPU has SSE2 from clang itself (`__SSE2__` among
      `clang -march=<cpu> -dM -E`'s macros, `native` included), so it
      keeps no CPU table: with SSE2 LLVM computes reals in SSE
      registers, IEEE's with no help, and poc drops store and reload, so
      `-opt 2` is both fast and right; without it, store and reload.
      Mixing links: i386's calling convention passes reals the same way
      for every CPU, so a program built for pentium4 links with the
      default i686 poc-rtl, whose real code just stays on the x87 path.
      Rejected: (1) detecting the CPU where poc compiles, as a default -
      what a modern build host makes would die of an illegal instruction
      on the Pentium II (fine as `-cpu native`, asked for); (3) choosing
      at run time (each real-using function compiled twice, picked by
      `cpuid` at startup) - doubles that code, GNU `ifunc` is not on
      OpenBSD so poc would dispatch itself, and it pays only for one
      binary shipped to old and new CPUs alike.
28. A setting for the collector's growth factor [done]:
    `doc/history/ongoing-work.md`.
29. The collector's settings from the environment [done]:
    `doc/history/ongoing-work.md`.
30. Large arrays and records copied by `memmove`, not as one LLVM value
    [done]: `doc/history/ongoing-work.md`. The calling convention
    changed, so the next release needs a new version number.
31. Free blocks over 512 bytes in bins by size, in `rtl/llvm`'s
    collector [done] (2026-12-23, found with polout, chosen by the user). They
    were on one list searched first-fit, and polout setting Lout's
    User's Guide in PDF spent 30% of its time walking it. Now there are
    24 bins, each up to twice the size of the one before; a request
    takes the first block of a bin past its own, and searches its own
    only if there is none. Measurements:
    `doc/developer/collector-performance.md`. `rtl/vax`'s collector
    still has the one list (item 33).
32. The mark stack doubles when it is full, in `rtl/llvm`'s collector
    [done] (2026-12-23, found with polout, chosen by the user). Lout's User's
    Guide needs 18,977 entries and the stack had 16,384, so half its
    collections traced every marked block a second time. A size given by
    `SetMarkStackCapacity` or `POC_HEAP_MARK_STACK` stays as given, and
    a stack that cannot grow overflows as before. Fixture
    `llvm-gc-mark-stack`. `rtl/vax`'s stack does not grow (item 33).
33. The VAX collector's big free blocks and mark stack [open]
    (2026-12-23). `rtl/vax`'s collector has what items 31 and 32 changed
    in `rtl/llvm`'s: one list, searched first-fit, of every free block
    over 512 bytes, and a mark stack of 16,384 entries that does not
    grow. Whether either costs a program on VMS anything has not been
    measured; from the code and `doc/developer/vms-memory.md`, probably
    little:
    - **Big blocks.** What made the list slow was polout's PostScript
      dictionaries, tables of 2,560 bytes and more. poc makes mostly
      small objects, and pointers of 4 bytes keep more records under
      512 bytes. All of poc's allocating, not only this list, was 10.9%
      of its samples (on atla, compiling for the VAX).
    - **Mark stack.** polout first overflowed it with between 30 and
      56 MB live; poc's peak on the guest is put at about 7.7 MB. How
      deep marking goes depends on the data's shape, so that does not
      show that poc never overflows. An overflow may cost more on VMS,
      since tracing the marked blocks again touches pages that may have
      been paged out.

    Porting is by hand: the VAX collector has its own allocation path
    (`nonEmptyClasses`, `AllocateNow`), and its `CFree` needs the block's
    size. The expected MACRO-32 and images of `GarbageCollectedHeap` are
    then regenerated and reviewed, and the suite run on the guest.
    Next: count the mark stack's overflows while poc compiles itself on
    the guest, and port item 32 only if there are any; item 31 waits
    for a program on VMS that needs it. Until then the logical name
    `POC_HEAP_MARK_STACK` gives a program a bigger mark stack.

34. poc on VAX/VMS runs the DCL procedure it writes (the user,
    2026-12-24) [open]. Now `POC HELLO.MOD` writes `HELLO.COM` and
    stops, and the user types `@HELLO`; on Unix the same command makes
    the executable. That poc "runs nothing there" was decided for poc on
    a Unix host (`doc/developer/vax-macro32-backend.md`, section 13),
    which stays as it is.
    - **How: `LIB$DO_COMMAND`**, of `@` and the procedure's full file
      specification, as the last thing poc does, once everything has
      succeeded and the procedure is closed. poc needs nothing back from
      it. `LIB$SPAWN` would keep poc's memory while MACRO and LINK run,
      take a subprocess (`PRCLM`), and share the job's quotas. If the
      call returns, poc reports its status, says which procedure to run
      by hand, and fails.
    - **Decided with the user**, for poc running on VMS:
      - `-build` runs its procedure by default.
      - `-library` runs `<NAME>_BUILD.COM` by default, but not
        `<NAME>_SETUP.COM`, which would silently switch the process from
        an installed copy of the library to the new one. The guide says
        to run it.
      - `-install-library` runs the installed copy's
        `<NAME>_BUILD.COM`, so that an installed library is complete.
      - `-compile` with `-vax-macro32` runs its procedure, which
        assembles the modules. With objects it writes none on VMS.
      - `-no-exec` writes the procedure and does not run it, for all
        four. For `vax-dec-vms` it is accepted on any host, silently on
        Unix, where poc never runs the procedure, so that one makefile
        or arguments file does for both. An LLVM target refuses it
        ("-no-exec is for -target vax-dec-vms"), since it could be taken
        to stop poc running clang or linking. A command that never
        writes a procedure refuses it, naming the four, as
        `-no-shared-library` is refused; `-compile` takes it with
        objects too, when it writes none.
      - With `-output-dir` the procedure sets its default directory to
        where the modules' files are, and restores the old one on every
        exit, a warning's included. `<NAME>_BUILD.COM` always does so,
        finding its own directory by `F$ENVIRONMENT("PROCEDURE")` as
        `<NAME>_SETUP.COM` does, so one written on Unix can be run from
        any directory too.
    - **The design** (`vax-macro32-backend.md`, section 24) settles the
      rest: the `.EXE` goes beside the procedure; a program's procedure
      names a directory only when `-output-dir` or `-o` does; and the
      default is restored after Ctrl/Y too.
    - **Steps:**
      1. A probe on the guest, before any design is written. Done
         2026-12-24; the results are below.
      2. The design, as a section of `vax-macro32-backend.md`, for the
         user's review: section 24, approved 2026-12-24.
      3. The procedures' `SET DEFAULT`. Done 2026-12-24, and run on the
         guest from other directories: a program's with `-output-dir`,
         with `-o` alone and under a rooted logical name, one whose
         `LINK` fails, `-compile -vax-macro32`'s, and a library's; and
         Ctrl/Y during a `WAIT` and during an image. The rooted name
         found a bug: `SET DEFAULT` refuses `DUA1:[A.][B]`, as RMS gives
         it, so its parts are joined.
      4. `-no-exec`, then running the procedure, for the four commands.
         Done 2026-12-25, with `-help`, poc(1), the Reference Guide's
         options and `NEWS.md`. The call is in a new runtime module,
         `rtl/vax/NextCommand.Mod`, not in `src/back/vax/vms`, since
         `make check-strict` refuses an external procedure in poc's own
         source; `src/back/vax/host` has its twin, never called. Fixtures:
         `poc-llvm-target-vax-options` (the refusals) and `vax-poc` (on
         the guest). A procedure poc has run sees the caller's DCL
         symbols, as one run by `@` does, so a symbol named `LIBRARY`
         breaks a library's.
      5. What calls poc on VMS. Done 2026-12-25: `-no-exec` in
         `BUILDVIAOBJ.COM`, which assembles `POCRTL.MAR` between poc and
         `@POC.COM` and compares without linking, `check-vax-kit -full`,
         `vax-stages` and `vax-guest-poc`; the `@` dropped in `vax-poc`,
         `check-vax-kit`'s programs and the examples' source kit.
      6. The guides. Done 2026-12-25: the VAX/VMS Guide (chapter 2;
         chapter 3, "Running the procedure"; chapters 4 and 17), the
         kit's `README.TXT` and the User's Guide's chapter 14.
    - **What the probe showed** (2026-12-24; a small program ending by
      `LIB$DO_COMMAND` of `@` a procedure, one that succeeds and one
      whose `LINK` fails under `ON WARNING THEN EXIT $STATUS`):
      - *The chained procedure behaves as the caller's next line.* It
        runs before the caller's own next line, and its status is what
        the caller sees: `$STATUS` was `%X00000001` for the good one and
        LINK's `%X1064109C` for the bad. The caller's `ON WARNING`, `ON
        ERROR` and `ON SEVERE_ERROR` each fired for the bad one, none
        for the good. A procedure that does not exist gives
        `%DCL-E-OPENIN` and `%X10018292`.
      - *It works from a procedure's last line*, with nothing after it.
      - *`SPAWN DOCMD ...`* runs it and returns its status, good or bad.
        *`Platform.System`* does too: 0, and 4252 (`109C` hexadecimal,
        the status's low word) for the bad one.
      - *In batch* (`SYS$BATCH`) the good and bad chains gave the same
        `$STATUS`, and `ON ERROR` fired. A job whose last line chains to
        the bad procedure ends with LINK's status, which `SYNCHRONIZE`
        returned. (`SPAWN` and `Platform.System` were not tried there.)
      - *Under MMK* (V3.8-1, in `MMK_DIR:` on the guest) an action that
        chains is followed by the next action, and a bad one stops MMK
        with `%MMK-F-ERRUPD` naming LINK's status; the actions after it
        did not run.
      - *Under MMS* (V2.6), interactively and in batch, the same: the
        next action follows a good chain, and a bad one stops MMS with
        `%MMS-F-ABORT` naming LINK's status. MMS itself wants a `BYTLM`
        of 13,000 (`%MMS-F-DRVINSQUO` at the 8,000 POC and POC2 had; the
        user raised both to 20,000).
      - *With no CLI* (`RUN/PROCESS_NAME=`) the call returns
        `LIB$_NOCLI`, `%X0015837C`, as the manual says.
      - *Length*: the manual's limit is 255 characters. 256 worked, but
        poc keeps to 255 and otherwise says to run the procedure by hand.
      - *A user-mode `SYS$OUTPUT` does not reach the procedure.*
        `DEFINE/USER_MODE SYS$OUTPUT X.TXT` lasts until poc's image
        ends, so poc's own output went to the file and the procedure's
        to the terminal. The guide should say to use `DEFINE` and
        `DEASSIGN`, or `@proc/OUTPUT=`. `tools/vax-guest-poc` runs poc
        this way, so it needs `-no-exec` (step 5).
      - Not probed: Ctrl/Y during the chained procedure (tried by hand in
        step 3, on a procedure the user ran).

35. `-vax-objects` and `-vax-macro32` refused for an LLVM target (the
    user, 2026-12-24; from item 34) [done]. `poc -vax-objects hello.mod`
    on Unix built for LLVM and said nothing of the option, where `-lto`
    or `-opt` with `vax-dec-vms` is an error. Now either option is an
    error, "-vax-objects is for -target vax-dec-vms", with any command,
    unless the target is `vax-dec-vms` or the command implies it
    (`-emit-macro32`, `-emit-vax-object`, `-emit-vax-image`): `Poc.Run`,
    `vaxOption`, where item 34's `-no-exec` goes too. No fixture, tool or
    makefile gave either without the target. Fixture
    `poc-llvm-target-vax-options`.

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
