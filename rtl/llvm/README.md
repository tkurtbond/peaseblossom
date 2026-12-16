# rtl/llvm

Runtime linked into LLVM-targeted programs: bespoke mark-sweep GC
(`GarbageCollectedHeap.Mod`, `ModuleTable.Mod`) and the library modules
listed below. Must run on Linux, NetBSD, OpenBSD, and FreeBSD (see
`AGENTS.md`). The library `poc-rtl` also holds `rtl/common`'s modules,
plain Oberon every target shares (`FileNames`; its `README.md`).

- `ModuleTable.Mod` - the registry of per-module GC root tables. The
  backend emits a table (`@.roots.<Module>`) for every module with
  pointer-typed module variables, and registers it at the top of the
  module's `_init`, only in a program that contains this module.
- `Console.Mod` - text output to standard output with voc's `Console`
  interface (`Flush`, `Char`, `String`, `Int`, `Ln`, `Bool`, `Hex`), unbuffered,
  over one `write(2)`. Imported like any module; needs only this directory
  on the import path.
- `Platform.Mod` - voc's `Platform` interface in full (Phase 12 step 5a):
  files by handle, file identities and times, the error tests, the
  clock, the environment, the working directory, signal handlers,
  `OSAllocate`/`OSFree`, `System`, `Exit`. An error code is the errno
  value, as in voc. What is the same on the four systems is called from
  here; the rest is in `Platform.c`, below.
- `Platform.c` - `Platform`'s part in C: open's flags, errno and its values,
  `struct stat`, the clock and signals differ between Linux and the
  BSDs (and NetBSD renames the functions), which only the system's own
  headers know. poc compiles a module's sibling `.c` whenever it compiles
  the module (`LLVMToolchainDriver.CompanionSource`), so it goes into
  `poc-rtl` and into any program that builds `Platform` from source.
- `VT100.Mod` - terminal control with ANSI escape sequences, voc's `VT100`
  interface (Phase 12 step 5b), written for poc: cursor movement, erasing,
  scrolling, colours and attributes, written through `Out`. Unlike voc's,
  every number is written whole and `DSR` sends its argument
  (vishap-bugs 33, 34).
- `Files.Mod` - Oberon files with voc's whole interface (`File`, `Rider`,
  `New`, `Old`, `Register`, `Read`/`Write` of a `SYSTEM.BYTE`, the typed
  riders in Oakwood's external format, the search path, ...) over C stdio,
  which is what keeps it portable across Linux and the BSDs. A new file is
  a temporary one until `Register`; a `File` dropped unclosed is closed by
  the collector's finalization, its temporary file deleted. Needs `NEW`,
  so the collector modules below are added to any program that imports
  it.
- `Modules.Mod` - voc's whole interface: the command line (`ArgCount`,
  `GetArg`, `GetIntArg`, `ArgPos`), `BinaryDir`, the list of modules and
  their commands (`ThisMod`, `ThisCommand`, `Free`) and voc's `Halt` and
  `AssertFail`. A program that contains this module gets a `main` taking
  argc and argv, which it passes to `Modules.Init` before any module body
  runs, and every module of it lists a descriptor with `ModuleTable` from
  its `_init` (Phase 12 step 5e): a command, an exported procedure with no
  parameters and no result, is then kept by the linker whether called or
  not. Other programs keep an argument-less `main` and no descriptors.
- `Args.Mod` - voc's V4 `Args` interface (`argc`, `argv`, `Get`, `GetInt`,
  `Pos`, `GetEnv`, `getEnv`), each over `Modules` or `Platform` as voc's
  is; `getEnv` is `Platform`'s, which tells a variable set empty from one
  not set.
- `Reals.Mod` - voc's `Reals` interface (Phase 12 step 5f), written for
  poc: powers of ten (`Ten`, `TenL`, correctly rounded through libc's
  `strtof`/`strtod`), the exponent field (`Expo`, `SetExpo`, `ExpoL`,
  `SetExpoL`), and the digits `Texts` writes a real from (`Convert`,
  `ConvertL`, exact for any size; `ConvertH`, `ConvertHL`, the bytes in
  hexadecimal, least significant first as voc's). It takes a real's bits
  as an integer, so it does not depend on the byte order.
- `Texts.Mod` - voc's `Texts` interface (Phase 12 step 5g), written for
  poc: Oberon texts as pieces of files and elements, with readers,
  scanners and writers and no display, kept in Oberon V4's file format.
  An element is stored by its handler and loaded by calling the command
  its module names (`Modules.ThisCommand`); one whose module is missing
  is kept as an alien. Reals are written from `RealDigits` and scanned
  with `strtof`/`strtod`, both correctly rounded. The module's header
  lists where it differs from voc's.
- `Oberon.Mod` - voc's `Oberon` interface (Phase 12 step 5h), written for
  poc: the stub of the Oberon system's module, with no display. `Par.text`
  holds the program's arguments, `Log` echoes what is inserted into it to
  standard output through `Out`, and `GetClock`/`Time` are `Platform`'s.
- `Out.Mod`, `In.Mod` - the Oakwood formatted output and input, with voc's
  interfaces. `Out` writes through `FormattedOutput` (unbuffered), and prints
  `REAL`/`LONGREAL` correctly rounded (`RealDigits.Mod`, big-integer
  arithmetic, no floating point); `In` reads standard input with
  `getchar`, its tokens recognized by `FormattedInput`, and real numbers
  with libc's `strtod`/`strtof`. `In`'s `Card`, `HugeCard` and `Peek` (the
  next character, left unread) are poc's own. `Out.Hex(i)` and
  `HexDigits(x, n)` are voc 5.4.3's (2026-12-08): `Hex` a blank and the low 32
  bits of `i` as 8 digits, as ETH Oberon's, and `HexDigits` at least `n`
  digits, 16 for a negative `x`.
- `OutStr.Mod`, `InStr.Mod` - `Out`'s output procedures appending to a
  string, and `In`'s reading from a string at a position it moves on
  (`PLAN.md`, "Ongoing library enhancements"). poc's own: voc has neither.
  Each `OutStr` procedure has a twin with `At` (`IntAt`) that appends at a
  position it moves on, `VAR pos`, instead of searching for the string's
  end. `OutStr` makes its text with `FormattedText`, as `Out` does; `InStr`
  reads with `FormattedInput`, as `In` does, its string a read-only
  parameter, never copied.
- `Err.Mod` - `Out`'s interface (`Open`, `Flush`, `Char`, `String`,
  `Int`, `Hex`, `HexDigits`, `Ln`, `Real`, `LongReal`, `Ten`, `IsConsole`) writing to
  standard error, unbuffered (Phase 11 A26). voc has no such module.
- `FormattedOutput.Mod` - the formatting `Out` and `Err` share, each
  procedure taking the descriptor to write to. Internal, like `RealDigits`.
- `FormattedText.Mod` - the text of each number `Out` writes, without its
  padding: what `FormattedOutput` writes and `OutStr` appends. Internal.
- `FormattedInput.Mod` - the tokens `In` and `InStr` read, over an abstract
  `Source` of characters (standard input for `In`, a `StringSource` for
  `InStr`). Internal.
- `FileDescriptorOutput.Mod` - the two OS calls under `FormattedOutput`,
  `Out` and `Err`: `Write` (`write(2)`) and `IsTerminal` (`isatty`). Phase
  11 D11 split them out so that voc compiles the rest (below).
- `RealDigits.Mod` - the exact decimal digits of a `LONGREAL`, rounded to
  any number of significant digits (nearest, ties to even): what `Out.Real`/
  `Out.LongReal` print from. Internal, not part of Oakwood. The same
  algorithm as `src/front/DecimalToDouble.Digits`, kept apart because poc's
  own source is strict Oberon-2 and this one uses `HUGEINT` and `SYSTEM`.
- `Strings.Mod`, `Math.Mod`, `MathL.Mod` - the remaining Oakwood basic
  modules, with voc's interfaces. `Strings` is plain Oberon-2 (plus
  `strtod`/`strtof` for `StrToReal`/`StrToLongReal`); `Math` and `MathL` are
  written over libm's double functions (the build links `-lm`), with voc's
  error codes and handler (`Math.ErrorHandler`, `Math.err`), and are not
  derived from voc's LGPL ones.
- `GarbageCollectedHeap.Mod` - the collector: calloc'd chunks of 16-byte
  granules, bump allocation plus a first-fit free list, mark-sweep with
  precise heap/global tracing (type descriptors, root tables) and a
  conservative machine-stack scan. `Allocate(size, tag)` is the interface
  `NEW` calls (Phase 9 step 5); `poc` adds both this and `ModuleTable` to
  any program that calls `NEW`, so a source module never imports them for
  that - it only needs this directory on the import path. The module's
  own header comment has the layout and the policy. It also has voc's
  finalization (`RegisterFinalizer`, `FinalizeAll`; Phase 12 step 5c):
  after the collection that finds an object unreachable, and for every
  object still registered when the program ends, traps included.
  `GarbageCollectedHeap.c`, its part in C, reads the stacks' words as
  defined when the program runs under valgrind, so that memcheck reports
  no stale stack slot the scan finds
  (`doc/developer/collector-under-valgrind.md`).
  `MarkRange`, `StackBase`, `SetStackScanner` and `RunningFinalizer` are
  exported for `Coroutines` only.
- `Coroutines.Mod`, `Coroutines.c` - Oakwood's `Coroutines` (`Init`,
  `Transfer`) plus `Free` and `DefaultStackSize`
  (`doc/developer/coroutines.md`): stacks of their own, `mmap`'d with a
  guard page, scanned by the collector through the heap's stack scanner
  while suspended. The C part has the context switch and the first frame's
  trampoline for x86-64, i386 and arm64, the stacks, and the traps' texts
  (16-18). `Platform.c` counts the signal handlers running, so that
  `Transfer` in one traps. Each stack is registered with valgrind, so that memcheck
  can follow a switch between two of them
  (`doc/developer/coroutines-under-valgrind.md`).
- `valgrind.h`, `memcheck.h` - valgrind 3.27.1's, unchanged (their own
  BSD-style licence, for these two files), for `Coroutines.c`'s
  `VALGRIND_STACK_REGISTER` and `VALGRIND_STACK_DEREGISTER` and
  `GarbageCollectedHeap.c`'s `RUNNING_ON_VALGRIND` and
  `VALGRIND_MAKE_MEM_DEFINED`: macros only, a few instructions that change
  nothing when the program is not run under valgrind, and their default
  value alone on OpenBSD and NetBSD. A later valgrind's copies can replace
  them. `make` rebuilds `poc-rtl` when one changes, and poc recompiles
  the `.c` files through clang's dependency files.
- `Tasks.Mod` - cooperative tasks over `Coroutines`
  (`doc/developer/tasks.md`): a task is an extension of `TaskDesc` with
  an exported `Run`; a FIFO run queue, `Yield`, `Join`, Mesa conditions,
  mutexes, channels of extensible records and a receive-only `Select`;
  `Sleep`, `After`, events a signal handler may `Post`, `AwaitReadable`
  and `AwaitWritable`, with time limits in `AwaitReadableFor` and
  `AwaitWritableFor`, and an idle step `SetIdleStep` replaces.
  Nothing preempts. The same file as `rtl/vax/Tasks.Mod` (fixture
  `tasks-same-source`); what differs by system is in `TaskWaiting`.
- `TaskWaiting.Mod`, `TaskWaiting.c` - `Tasks`' system part: the
  monotonic clock, the idle wait (`poll` on the descriptors tasks wait
  for and a self-pipe, which `Wake` writes to), and the traps' texts, 19
  (all tasks blocked) and 20 (misuse, by case).
- `TaskInput.Mod` - standard input read by a task (`doc/developer/tasks.md`,
  Phase 11): `Char`, `Line` and `Done`, meaning what `In`'s do, with
  `In`'s read-ahead rule. When its buffer of 4 KiB is empty the task
  waits by `Tasks.AwaitReadable(0)` while the others run, then reads by
  one `Platform.Read`; `O_NONBLOCK` is never set. A program reads
  standard input through `In` or through `TaskInput`, not both.
- `StopRequests.Mod`, `StopRequests.c` - the requests to stop a program
  catches to stop cleanly (PLAN.md, "Ongoing library enhancements", 7):
  SIGINT and SIGTERM, each caught once (`SA_RESETHAND`), so that the next
  ends the program; `Latest` tells which came last, and a notifier, run
  in the handler and counted in `Platform.c`'s handlers running, may post
  a `Tasks.Event`. The same interface as `rtl/vax/StopRequests.Mod`.

Written in ordinary Oberon-2 over `SYSTEM.ADDRESS` (no pointer variables),
except the C parts (`Platform.c`, `Coroutines.c`, `TaskWaiting.c`,
`StopRequests.c`), so
poc compiles them itself; a program picks them up through the import
path - the `llvm-gc-*` fixtures set `POC_IMPORT_PATH=../../../rtl/llvm`.
Sources use the `.Mod` spelling; `ReadModuleSource` finds either.
voc compiles five of these for Stage 0 (Phase 11 D11), so that the
voc-built poc writes its errors to standard error through the same `Err`:
`RealDigits`, `FormattedText`, `FormattedOutput` and `Err` from here, over
`rtl/voc/FileDescriptorOutput.Mod`, voc's version of the one module that
calls the operating system. They must stay within what voc accepts.
