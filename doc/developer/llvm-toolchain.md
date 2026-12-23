# The LLVM toolchain and how poc drives it

Moved here from `AGENTS.md` on 2026-09-27, which keeps a summary of each
point below.

Used by `poc`'s Phase 8+ LLVM backend (`PLAN.md`) — `LLVMToolchainDriver.Mod`
shells out to these rather than linking against LLVM's own C++ API.

- Installed via system packages (Fedora), both on `PATH`: `/usr/bin/clang`,
  `/usr/bin/llc`.
- Version confirmed 2026-09-18: `clang version 22.1.8 (Fedora
  22.1.8-4.fc44)`, matching `llc`'s `LLVM version 22.1.8`. Host target
  triple: `x86_64-redhat-linux-gnu`; host default data layout:
  `e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128`
  (from `clang -S -emit-llvm` on an empty `int main(){return 0;}`).
- **Large records and fixed arrays are never LLVM values** (2026-12-22;
  `PLAN.md`, implementation enhancement 30): one of more than 16 bytes is
  copied by `llvm.memmove`, and as a value parameter is passed by its
  address, the procedure copying it on entry (an external procedure's is
  still passed as a value). clang splits a load or store of such a value
  into one for each element, and its time grew out of all proportion: 87 s
  for a module that now takes 0.13 s.
- **Build invocation: one `.ll` and one object per module** (Phase 12 step
  2a, 2026-09-27; until then a single `clang <program>.ll -o <exe>`, Phase 8
  step 1). `-emit-llvm-ir` writes `<Module>.ll` for every module of the
  program, `-build` also runs `clang -c` on each to `<Module>.o` and links
  the objects with one more `clang`. Each module's `_init` runs its body
  once, after calling its imports' `_init` in IMPORT-list order (voc's
  order is alphabetical); `main`, in the main module's `.ll`, calls the
  runtime's and then the main module's. Each module's object defines
  `<Module>.-key.<hash of its .sym>` and refers to its imports' keys, so an
  importer links only with the interface it was compiled against (step 2b;
  `-build` and `-emit-llvm-ir` write the main module's `.sym` too).
  **Libraries** (step 2c): `poc -library <name> <file>...` builds the
  modules of those files (their imports must be among them or in a library)
  into `<output-dir>/<triple>/<O2|OC>/`: `.sym`/`.ll`/`.o` per module,
  `lib<name>.a`, `lib<name>.so` (`.so.0.0` on OpenBSD), the manifest
  `<name>.library` and `<Module>.owner` files. The library path is
  `-library-path` (repeatable), then `POC_LIBRARY_PATH`, then
  `<poc's dir>/../lib/poc`; `-clear-library-path` drops all three. A
  module a library on the path has is taken from it, never from source;
  `-build` links the libraries' archives, `-shared-libraries` their shared
  libraries. `-no-shared-library` builds a library with no shared object
  (`no-shared` in the manifest), for code that cannot be linked into one;
  `doc/developer/static-only-libraries.md` has why and the rules: a
  library with a shared object cannot need it, and `-shared-libraries`
  names its archive by path, with a warning, library by library. poc
  refuses a module two libraries have, a library
  compiled against another's old keys (`src/driver/Libraries.Mod`), and,
  since Phase 13 step 1, a library whose manifest's `poc <version>` line
  is missing or names another version than `Version.number`; it warns
  when a library's module hides another library's or differs from source
  beside the program, and follows an import found nowhere with notes on
  where it looked (step 2e). A module with no source can be given as its
  `.sym` and `.o`, to `-build` (found on the import path) and to `-library`
  (named by either file): poc checks the pair against the object's own
  symbols, read with `nm -P`, where each module defines
  `<M>.-key.<O2|OC>.<hash>` and `<M>.-target.<triple>` and refers to its
  imports' keys (step 2f; every object is compiled `-fPIC`). `poc -compile
  <file>...` (voc's `-c`) makes a module's `.sym` and `.o` without a
  program. `poc -install-library <name>` copies a library into `-output-dir`
  or poc's own `../lib/poc`; a program's run-time search path has each
  shared library's directory relative to it (`$ORIGIN`) and absolute,
  except one in poc's own `../lib/poc`, an installed library, which has
  only the absolute directory (Phase 13 step 3). Under `-g` a library is
  built in, and looked for first in, `<triple>/<O2|OC>-g/` (a base
  without it is searched as usual), so `poc -g` links poc-rtl's copy with
  debug information and other programs the plain one. poc finds its own
  `../lib/poc` through any symbolic links to it.
  `make` builds `rtl/llvm` as the library `poc-rtl` into
  `build/lib/poc/<host triple>/{O2,OC}` (step 2d), so a program links the
  runtime already compiled; the bootstrap stages use `-clear-library-path`
  and compile it from source. A
  `.ll` file emitted by `LLVMCodeGenerator.Mod` must set its own `target
  datalayout`/`target triple` explicitly (matching the values above for the
  host, or the `-target` flag's chosen triple) — omitting them makes clang
  silently substitute the host triple with a `-Woverride-module` warning,
  which would mask a real target mismatch on cross-compiles. The driver
  also passes `-lm` (Phase 10 step 6): `rtl/llvm`'s `Math`/`MathL` call libm,
  a library apart from libc on Linux and all three BSDs, and `clang` does not
  link it by itself (an undefined `sin` at link time).
  **Stack alignment on 32-bit x86 BSDs** (2026-09-21): the i386 System V ABI
  keeps the stack 16-byte aligned at a call, and the C library there is built
  on it (NetBSD's libm does aligned SSE moves through the frame pointer), but
  LLVM assumes it only for i386 Linux - for NetBSD, OpenBSD and FreeBSD i386 it
  assumes 4 - and a process starts `main` with the stack at 4 modulo 16. So
  for a 32-bit x86 triple whose OS is one of those BSDs (`LLVMTypes.
  NeedsStackRealignment`) poc emits the module flag
  `override-stack-alignment` = 16 (LLVM keeps every call it emits aligned) and
  `"stackrealign"` on `@main` (the one frame that starts misaligned); either
  alone still crashed `sin` on NetBSD. Linux and all 64-bit and ARM targets get
  neither, so their IR is unchanged (`llvm-stack-realign`).
  **The CPU for 32-bit x86** (2026-11-18): every clang command for a
  32-bit x86 Linux target gets `-march=i686`, after the `-O` level
  (`LLVMTypes.TargetCPUOption`); clang's default there, pentium4, uses
  SSE2, reals included, which the Pentium II poc must run on lacks. Other
  targets keep
  clang's default CPU (`32-bit-x86-cpu.md`, fixture `llvm-x86-32-cpu`).
- **A module's part in C** (Phase 12 step 5a, decided with the user
  2026-10-02): a C file beside a module's source with the same base name
  (`rtl/llvm/Platform.c` beside `Platform.Mod`) is compiled by `clang -c`
  for the target, `-fPIC` and the same `-O` level (and `-flto` under
  `-lto`), whenever poc compiles the module from source, to `<Module>.c.o`
  beside the module's object. That object goes wherever the module's
  goes: into the link, into a library's archive and shared library, and
  into `-compile`'s output; a module given as its `.sym` and `.o` (or
  `.ll`) brings the `<Module>.c.o` beside that file, if there is one
  (`LLVMToolchainDriver.CompanionSource`/`CompanionObject`). Each `poc
  -c-flag <arg>` (Phase 13 step 2) adds `<arg>` to that clang command:
  `-I<dir>` for a header elsewhere, `-D<name>`; fixture `poc-c-flag`. It is for what
  an Oberon declaration cannot follow because poc does not know which of
  the four systems it compiles for: flag and errno values, structure
  layouts, NetBSD's renamed functions. Such a file's own names should
  contain `-` (through `__asm__` labels, as `Platform.c`'s do:
  `Platform.-open`), so that they never match a module's. Fixture
  `llvm-c-part`.
- **Optimization level** (Phase 11 D13, 2026-09-26): `poc -opt <level>`
  makes `-build` pass clang `-O<level>`, one of `0`, `1`, `2`, `3`, `s`, `z`,
  `g` (not `-O<level>` itself: poc's `-O2`/`-OC` are voc's size-model flags).
  The default is `-O2`, but `-O0` for 32-bit x86, whose reals are x87
  arithmetic (`doc/developer/language-extensions.md`, "Overflow, division and reals";
  poc must run on a Pentium II, so no SSE2). `SYSTEM.GET`/`PUT`/`MOVE` are
  volatile, so an optimized build keeps them. `make check-opt2` builds
  everything at `-O2`, Stage 1/2 included (in `build/opt2`).
- **Link options** (Phase 12 step 1, 2026-09-27): `poc -static` makes
  `-build` pass clang `-static` (a fully static executable; on Linux it needs
  `glibc-static`, on OpenBSD it is a static PIE); `poc -link <arg>`, repeatable,
  passes `<arg>` to clang as one word, after the objects and before `-lm`
  (`-link -lz`, `-link -L<dir>`); `poc -verbose -verbose` prints the clang command on
  stderr (a single `-verbose` the source and `.sym` files read and
  written, since "Ongoing implementation enhancements" 18). Fixture `poc-link-flags`.
- **Object files on the command line** (designed and, for LLVM,
  implemented 2026-10-27, `PLAN.md`,
  "Ongoing implementation enhancements", item 9; the VAX's part is
  `vax-macro32-backend.md`, section 13.1). An object poc did not compile,
  from C, assembly or anything else, named among `-build`'s or
  `-library`'s files, linked into the program or put in the library.
  Before, `poc -build Hello.Mod foo.o` silently dropped `foo.o` (after
  the program's file `-build` looked only for `.cld` files), `poc -library
  L Hello.Mod foo.o` failed with "cannot open foo.sym", and `-link foo.o`
  worked for a program but not for a library, whose manifest recorded the
  relative path `foo.o` for every program while `libL.a` and the shared
  library lacked it. `Poc.CollectBuildFiles` and `ReadMembers` find the
  objects, `LLVMToolchainDriver.AddObjectFile` adds them to every link
  and archive (`AppendObjects`).
  1. *What is an object.* A file whose name ends in `.o`, with no `.sym`
     beside it: a `.o` with one stays a compiled module (Phase 12 step
     2f). For `vax-dec-vms`, a `.obj` in any case (section 13.1).
  2. *Which commands take one.* `-build`, and a file with no command,
     after the program's file, mixed with `.cld` files for the VAX; and
     `-library` among its files. Any other command refuses one, "an object
     file is linked only by -build or -library", as `.cld` files are
     refused now. In `-build` a compiled module's `.o` is refused: the
     module is found through the import path, and would be linked twice.
  3. *`-build`.* The objects go into clang's link in the order given,
     after the modules' objects (and their C parts') and before the
     libraries and `-link`'s arguments, so that they may call into those
     libraries.
  4. *`-library`.* Each object goes into `lib<name>.a` and the shared
     library, after the modules' objects. It must be position-independent
     for the shared library: that is its maker's job, and the linker says
     so if it is not. `ar` keys an archive's members by base name, a
     second member of a name replacing the first, so poc refuses an object
     whose base name is a module's `<M>.o`, a C part's `<M>.c.o` or
     `<M>.cpp.o`, or another object's, and one whose name has a space,
     which the manifest's line cannot hold. The manifest gets an `object
     <name>` line, a record only: a program needs nothing new, since the
     object is inside the archive and the shared library, which
     `-install-library` copies as before. A C++ object
     still needs `-link -lstdc++`, since poc cannot tell it is C++. Under
     `-lto` the objects are linked as they are, native code beside
     bitcode, which the linker's plugin allows.
  7. *Documents and fixtures.* The User's Guide's `-build`, `-library` and
     C parts sections, `poc.1` and `-help`; fixtures for a program and a
     library with an object (a C file compiled by the fixture with
     `clang -c -fPIC`), and for each refusal: fixture `poc-object-files`.
     (5 and 6 are the VAX's.)
- **Whole-program optimization** (Phase 12 step 2g, 2026-09-27): `poc
  -lto` compiles each module to LLVM bitcode (`clang -c -flto`) and links
  with `-flto` (on NetBSD also `-fuse-ld=lld`: its GNU ld cannot), so
  LLVM inlines and removes code across modules. A module given as its
  `.sym` and `.ll` takes part (its key, target and imports read from the
  text, `Libraries.ReadIR`); a library built with `-lto` says `lto` in its
  manifest and makes any link of its archive use `-flto`. A bitcode `.o`
  beside a `.sym` is refused without its `.ll`: `nm` cannot read bitcode
  on OpenBSD or NetBSD. For 32-bit x86 NetBSD `-lto` is ignored with a
  warning unless poc runs on 32-bit x86 NetBSD itself (its clang's own
  target): GNU ld cannot link bitcode, and on NetBSD amd64 lld's
  dynamically linked i386 executables fail with "Exec format error"
  (artos), while on i386 NetBSD they run (yishana, 2026-10-08). `make check-lto` runs the suite with `-lto` (not
  part of `make check`). Fixture `llvm-lto`.
- **Objects reused** (Ongoing implementation enhancements, item 3, decided
  with the user 2026-10-08): building poc took 29 s, 28 of them `clang -c`,
  so poc still reads, checks and writes the IR of every module from source
  but skips `clang -c` when the object would be the same. The stamp is the
  FNV-1a hash (`ModuleInterface.HashStart`/`HashText`/`HashFileBytes`) of
  the `clang -c` command and the `.ll`; the `.ll` gets
  `@<M>.-build.<stamp> = constant i8 0`, and the object is reused when
  `nm -P` shows it defines that symbol (`LLVMToolchainDriver.
  ObjectDefines`). A C or C++ part is compiled with `-MD -MF <obj>.d`; its
  stamp hashes the command and every file the `.d` names, and is appended
  to the `.d` as `# poc-build <stamp>` (`DepsStamp`). Content, not file
  times, decides, so a makefile's `poc -compile` and a later `-build` agree,
  and `touch` changes nothing. Not under `-lto` (`nm` cannot read bitcode
  on the BSDs), nor for a module given as its `.sym` and `.ll`, nor in
  `-library` (`CompileModules`' `reuse`: a library's directory is
  installed, and a `.d` names the build's files); `poc -rebuild` turns it
  off. So that a module's IR does not depend on the rest of the program, a
  module declares only the runtime procedures its code calls
  (`LLVMCodeGenerator.EmitImportDeclarations`), no longer every procedure
  of `ModuleTable`, `GarbageCollectedHeap` and `Modules` whenever the
  program has them: otherwise `poc -compile A.Mod`, with no runtime, and a
  `-build` whose program has it wrote different `A.ll`s. Fixture
  `llvm-object-reuse`.
- **Debug information** (Phase 11 A16, stage (a), 2026-09-26): `poc -g`
  emits DWARF metadata for gdb and lldb - the procedures' names
  (`List.Insert`, `List.Insert.Find` for a nested one,
  `List.NodeDesc.Print` for a type-bound one, `List_init` for a module
  body) and the source lines, so a breakpoint by name or `file:line` and a
  backtrace work. It leaves the optimization level alone; debug at
  `-opt 0` or `-opt g`. The language claimed is C (`DW_LANG_C99`): DWARF
  has no code for Oberon, and lldb supports neither Modula-2 nor Pascal
  (gdb users can `set language modula-2`). Every instruction of a
  procedure or module body carries its statement's position, attached by
  `LLVMCodeGenerator.WriteLn`; a procedure's prologue carries none, so a
  breakpoint stops at the first statement. Stage (b), the same day:
  parameters (value and plain `VAR`) and local variables of the basic
  types, so `info args`, `info locals`, `print` and lldb's `frame
  variable` show them (`LLVMCodeGenerator.DeclareDebugVariable`, a call of
  `llvm.dbg.declare` on each one's slot). Each basic type is a typedef of a
  DWARF base type under its Oberon name, so lldb shows `(INTEGER) n = 3`,
  not `(short)`. A one-byte integer (`SHORTINT`, `SYSTEM.INT8`) shows as
  a character too (`5 '\005'`), since C's only one-byte integer is
  `char`; a `SET` as its number. Stage (c), the same day: records (field
  by field, the base type's first, as a structure named `Module.T`, or
  `Module.P^` for the record a `P = POINTER TO RECORD ...` points to),
  fixed arrays, pointers (to what they point to, so `p->next->x` works),
  procedure variables, `SYSTEM.PTR`, `VAR`
  record parameters and receivers, and module variables. Each module is a
  compile unit of its own, so a name finds the current module's variable
  first. Fixture `llvm-debug-info` (gdb 7 or later - on OpenBSD the
  `gdb` package's `egdb`, as the base gdb 6.3 cannot read it - else lldb;
  skipped with neither). Stage (d), the same day: an open-array
  parameter is an array whose lengths are artificial variables `LEN(a)`,
  `LEN(a, 1)`, ... (as clang describes a C variable-length array); a
  pointer to an open array points to its heap block, `{len, data}`, with
  `data`'s counts DWARF expressions that read `len`; a nested procedure
  shows the enclosing procedure's variables it uses. A by-reference
  argument is described through a stack slot (`DW_OP_deref`), since its
  register is reused. gdb shows all of it; lldb 22 does not evaluate
  those counts: element access (`p->data[2]`, `a[1]`) and the lengths are
  right, but it prints a multi-dimensional open array, and a heap open
  array as a whole, wrongly or empty - as it does C's multi-dimensional
  variable-length arrays. A `VAR` record shows its static type; its
  hidden type tag is not used.
- `llc` is **not** part of the normal build path — reserved as an optional
  `-dump-asm`-style debug aid for reading generated assembly in golden-file
  tests. Usage: `llc <file>.ll -o <file>.s` (its default output filetype is
  already textual assembly; unlike `clang`, it has no `-S` flag — passing
  one is a hard CLI error, `Unknown command line argument '-S'`).
- **Versions on the other hosts**: the BSD hosts' plain `clang` is 19
  (OpenBSD, FreeBSD) or 21 (NetBSD); the User's Guide asks for 19 or later.
- **Version and identity** (Phase 13 step 1): `src/driver/Version.Mod` is
  the one place the number is kept (0.x.y); `tools/build-info` writes
  `build/gen/BuildInfo.Mod`, the commit (`-dirty` with changed tracked
  files, empty without `.git`, a tarball's `COMMIT` file otherwise), on
  every `make` and in each bootstrap stage. `poc -version` prints both, the
  target and size model, and clang's version.
- **Installing** (Phase 13 step 3): `make install` (`PREFIX`, `DESTDIR`,
  `BINDIR`, `LIBDIR` = `$(BINDIR)/../lib`, `MANDIR`, `DOCDIR`) installs
  the Stage 2 poc, `poc(1)` and poc-rtl for the host triple, both size
  models, each also built with `-g` in `<O2|OC>-g/`; `make uninstall`
  removes them; `make check-install` (not part of `make check`) installs
  into a scratch `DESTDIR` and runs `test/install/check.sh` with only that
  poc and clang on `PATH`.
- **Building a program** (Phase 13 step 2): `poc <file>` is `poc -build
  <file>`, and without `-o` the executable is named after the module, in
  the current directory. `-build`, `-library` and `-compile` say nothing
  on success; `-help` lists every command and option on standard
  output (since 2026-10-05; it was a short summary, and a bad command
  line printed a different, longer list).
- **RELRO on NetBSD** (Phase 13 step 8, 2026-10-03): poc passes
  `-Wl,-z,relro` when it links a program or a shared library for NetBSD
  (`LLVMToolchainDriver.AppendHardeningOptions`). Plain `clang` and `gcc`
  there give no `GNU_RELRO` segment, though the system's programs and
  pkgsrc's have one, from their build systems; Linux's, OpenBSD's and
  FreeBSD's linkers give one unasked. Fixture `llvm-relro` checks a program
  and a shared library on every host.
