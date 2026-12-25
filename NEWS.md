# NEWS

What changed in each release of Peaseblossom, newest first. Each section
is `## x.y.z (yyyy-mm-dd)`. The full notes of each release are on
[its page on GitHub](https://github.com/tkurtbond/peaseblossom/releases).

**With every release, rebuild your libraries**: poc refuses a library
(`poc -library`) written by another version. `-install-library`
reinstalls them over the old copies. A program built for the VAX against
the installed libraries needs a VMS installation from the kits of the
same version. The sections below mention compatibility only where there
is more to it than that.

## Unreleased

- **Changed: poc on VAX/VMS runs the DCL procedure it writes**, so that
  `POC HELLO.MOD` makes `HELLO.EXE`, as `poc hello.mod` makes an
  executable on Unix. `-build`, `-compile`, `-library` and
  `-install-library` run their procedure as poc ends, and poc's status is
  the procedure's. A library's `<NAME>_SETUP.COM` is still yours to run.
  `-no-exec` leaves the procedure to you: give it when something must
  happen first, such as assembling `POCRTL.MAR`. A procedure of yours
  that runs poc and then `@HELLO` still works, and links twice.
- **A procedure poc on VAX/VMS writes with `-output-dir`, or with a
  directory in `-o`, runs from any directory**, and so does a library's
  `<NAME>_BUILD.COM`: it sets its default to its files' directory and
  restores yours.
- **Changed: `-vax-objects` and `-vax-macro32` are errors for an LLVM
  target**, where poc ignored them: `poc -vax-objects hello.mod` on Unix
  now fails with "-vax-objects is for -target vax-dec-vms".
- **Fixed:** building for VAX/VMS with `-o` in a directory that does not
  exist stopped poc with a message of the runtime's and status 99. Now
  poc says there is no such directory, before it compiles anything, and
  fails with status 1. (`-output-dir` makes its directory; `-o` does
  not, for either back end.)

## 0.23.0 (2026-12-23)

- **A faster garbage collector**, in the LLVM back end's runtime, for
  programs with many large blocks or deep data structures. Free blocks
  of more than 512 bytes are kept in 24 lists by size, not on one list
  searched from its start; and the mark stack doubles when it is full,
  where a collection that needed more than its 16,384 entries went over
  all the live data again. A size given with
  `GarbageCollectedHeap.SetMarkStackCapacity` or `POC_HEAP_MARK_STACK`
  stays as given.

## 0.22.0 (2026-12-22)

- **Large arrays and records compile much faster** with the LLVM back
  end. One of more than 16 bytes is copied by `memmove`, not as one LLVM
  value, which could take clang from half a minute to hours.
- **Changed: how large value parameters are passed** by the LLVM back
  end. An array or record of more than 16 bytes is passed by its
  address, and the procedure copies it on entry. **Compile your own
  objects again**: code from an earlier poc must not be linked with code
  from this one. C code that calls an Oberon procedure with such a
  parameter must pass its address. In `P(a, F())`, a change that `F`
  makes to a large `a` is now seen by `P`.
- Fixed: a named string constant can be passed to an `ARRAY n OF CHAR`
  value or read-only parameter of any size.
- Fixed: a guarded `VAR` record parameter can be used as a record value,
  `x := r(T)`.
- Fixed: with `-trap-location`, a type guard that fails on the argument
  of a `VAR` parameter is reported at the guard, not at the call.

## 0.21.0 (2026-12-16)

- **`FileNames`**, a new runtime module, takes file names apart, asks
  questions of them and builds them, in Unix, Windows or VMS syntax,
  whatever system it runs on.
- **`Directories`** has `FileNames`' procedures in the host's own
  syntax, `FullName`, `DefaultDirectory`, and a listing of a directory's
  entries (`OpenListing`, `NextEntry`, `ListingFailed`, `CloseListing`).
- **Incompatible:** `Directories.MakePath` is now a function that
  returns whether the name fit, and `MakeSubdirectory` is now the
  function `SubDirectory`. On VMS, a bare device now stands for its
  default directory, not its top directory.
- **The collector's settings from the environment:** `POC_HEAP_LIMIT`,
  `POC_HEAP_CHUNK`, `POC_HEAP_GROWTH`, `POC_HEAP_FUTILE` and
  `POC_HEAP_MARK_STACK` (on VMS, logical names), which win over the
  program's own calls.
- **`GarbageCollectedHeap.SetGrowthFactor`** sets how far the heap grows
  after a collection, 125 to 1000 per cent of the live data.
- The Reference Guide has Oberon-2's syntax as Appendix A, and syntax
  diagrams as Appendix B.
- The VAX/VMS kits' `BUILD.COM` reports each step's start, end and CPU
  time, and the totals.
- Fixed: a real constant whose scale factor has no digit (`1.0E`) is now
  an error.

## 0.20.0 (2026-12-12)

- **`poc -check -index`** writes a name index for language servers such
  as pocls: each name's declaration, what each use of a name refers to,
  and where procedures and records begin and end. Not in poc for
  VAX/VMS.
- **The parser recovers after a mistake**, goes on, and reports each
  mistake once.
- Fixed: `SIZE` of a record with a field of an undeclared type no longer
  stops poc with a floating point exception.
- Fixed: a record that holds an extension of itself with no pointer
  between is now refused.

## 0.19.0 (2026-12-08)

- **`Out.Hex` as in voc 5.4.3**: `Hex(i)`, in `Out`, `Err` and `OutStr`,
  writes a blank and the low 32 bits of `i` as eight digits. The new
  `HexDigits(x, n)` writes as many digits as `x` needs, at least `n`.
- **Incompatible:** the old two-argument `Hex(x, n)` is an error: call
  `HexDigits(x, n)`, with 1 for an `n` of 0.
- Building poc with Vishap Oberon now needs voc 5.4.3.
- Fixed: `VT100.ResetBold` writes SGR 22, which turns bold off, not SGR
  21, which many terminals take as double underline.

## 0.18.0 (2026-12-08)

- **poc compiles much faster, most of all on VAX/VMS**, where on an
  emulated MicroVAX 3900 it compiles itself in 100 s of CPU instead of
  773 s. On every target it reads each imported interface once a run.
- **Faster code on VAX/VMS** for `IN`, `ODD`, `IS`, `HUGEINT`
  comparisons and `DIV` and `MOD` by a power of two. The collector there
  grows the heap to twice the live data.
- What a module does not export gets internal linkage in the LLVM back
  end, so LLVM may inline it or drop it.
- Fixed: `-strict` with `-compile` or `-library` reports every
  extension, as it does for a program, so a module that got through
  before may now be refused.
- Fixed: on VAX/VMS, making a program of `GarbageCollectedHeap` itself
  no longer fails with internal errors.

## 0.17.0 (2026-12-03)

- **`poc -show-module <module>`** prints a module's interface by its
  name, as voc's `showdef` does.
- **`-verbose` has two levels.** Once, it lists the source and `.sym`
  files poc reads and writes; twice, also every command it runs.
  **Incompatible:** one `-verbose` no longer shows clang's and the
  link's commands.

## 0.16.0 (2026-12-02)

- **A `NEW` the heap cannot satisfy always traps** (11; on VAX/VMS,
  `LIB$_INSVIRMEM`), saying where. **Incompatible:** it never leaves
  `NIL`, and the option `-trap-heap-exhausted` is gone.
- **Out-of-memory hooks**, `GarbageCollectedHeap.AddOutOfMemoryHook` and
  `RemoveOutOfMemoryHook`, let a program free memory before that trap.
- The heap grows all the way to its ceiling, and there a `NEW` gives up
  after five collections in a row that each leave under 2% free
  (`SetFutileCollectionLimit`), rather than collecting for minutes.
- **An argument a command does not take is reported**, not ignored.
- An import cycle among source modules is reported as one, with its
  path.
- Fixed, on VAX/VMS: lines of `Out` lost when a fault came before
  anything was written, or after a warning's or an error's traceback.
- Fixed: the VAX back end accepts an `&` or `OR` value nested a few
  deep.
- Fixed: the trap for a `NEW` length that is not positive says zero too.

## 0.15.0 (2026-11-20)

- **Indexing a string constant**: with `CONST hex = "0123456789ABCDEF"`,
  `hex[0]` is a `CHAR` constant, `hex[i]` is index-checked, and
  `LEN(hex)` is 17. `-strict` rejects it.
- **`In.Peek`** gives the next character of standard input, left unread.
- **`OutStr`'s `At` twins**, such as `IntAt`, append at a position they
  keep, without searching for the string's end each time.
- valgrind's memcheck no longer reports the collector's scan of the
  stack.
- On 32-bit x86 Linux, clang is given `-march=i686`, so programs run on
  a Pentium II.
- Fixed: on 64-bit targets the collector could free a reachable object
  of a record with no fields.
- Fixed: `Int` and `LongInt` in `In` and `InStr` clear `Done` for a
  number too large, rather than truncating it.
- Fixed: `Files` on 32-bit targets truncated a position of 2^32 or more.
- Fixed: `MAX(SYSTEM.ADDRESS)` and `MIN(SYSTEM.ADDRESS)` are accepted.
- Fixed: poc crashed on a module or procedure with no name.
- Fixed: the VAX back end refused to index a structured constant with a
  variable.
- The LLVM back end folds a constant selection from a structured
  constant.

## 0.14.0 (2026-11-16)

- **`StopRequests`**, a new runtime module, lets a program stop cleanly
  on SIGINT or SIGTERM, or CTRL/C on VAX/VMS.
- Fixed, on VAX/VMS: `Tasks`' deadlines no longer move when the clock is
  set. A program that uses `Tasks` must be linked again on a VMS whose
  executive differs; `@BUILD` does so.
- Fixed: `TaskInput` on VAX/VMS took a mailbox's small messages for the
  end of the input, and on POSIX an interrupted read.
- Fixed: a task's first `Platform.GetClock` could overrun a small stack
  on NetBSD amd64 and OpenBSD i386.

## 0.13.1 (2026-11-16)

- Fixed: valgrind's memcheck reported false errors in programs that use
  `Coroutines` or `Tasks`.

## 0.13.0 (2026-11-15)

- **`Tasks.AwaitReadableFor` and `AwaitWritableFor`** wait for a file
  descriptor for a limited time (POSIX only).
- **The VAX/VMS Guide's examples as source**, a second kit for a VMS
  site with poc installed. Both examples kits now have `Queens` and
  `WordSets`.

## 0.12.0 (2026-11-15)

- **`Coroutines`**, a new runtime module on both back ends, with
  Oakwood's `Init` and `Transfer`.
- **`Tasks`**, cooperative tasks over it, with conditions, mutexes,
  channels, `Select` and timers, and **`TaskInput`**, which reads
  standard input as a task.
- The rules for threads and signal handlers are written down: a program
  has one thread, and a handler only sets the program's own variables.
- **Debian packages**, for Debian 13 on amd64 and arm64.
- `make examples` and `make examples-vax` build the guides' example
  programs, the VAX/VMS Guide's as a kit, which the release carries.

## 0.11.2 (2026-11-07)

- **`BUILDVIAOBJ.COM`** in the VAX/VMS base kit rebuilds poc on VMS from
  its own source through its object back end. The compiler is unchanged.

## 0.11.1 (2026-11-06)

- Fixed: on LLVM targets, a string literal passed to a procedure called
  inside an array index, `a[F("ab")]`, or a set's element failed to
  build.

## 0.11.0 (2026-11-02)

- **Predeclared unsigned types**, `SHORTCARD`, `CARDINAL`, `LONGCARD`
  and `HUGECARD`, and **`VAL(T, x)`**, the way between them and the
  signed types with no import of `SYSTEM`. `-strict` rejects them.
- `In.HugeCard` and `InStr.HugeCard` read a `HUGECARD`.
- **`-no-shared-library`** makes a library with only an archive.
- **Incompatible:** a function procedure called as a statement is an
  error, as the report requires.
- Fixed: a `.sym` file was left behind after an error in a module's
  interface, and an importer could use it.
- Fixed: an import of a file that declares a module of another name now
  says so, and `-compile` no longer calls a file on the command line an
  imported module.
- Fixed: the repository checks out on a file system that ignores case.

## 0.10.1 (2026-10-28)

- Fixed: on VAX/VMS, the collector did not scan the stack of a program
  whose only `NEW` is in a library, and could free objects in use.
- On LLVM targets, a program that never allocates no longer links the
  collector.

## 0.10.0 (2026-10-28)

- **External variables**: `VAR ["C", "environ"] environment-:
  SYSTEM.ADDRESS;` names storage that another object defines. `-strict`
  rejects them.
- **Object files on the command line**, linked by `-build` and put in
  the library by `-library`, on both back ends.
- **Linker options for VAX/VMS**, from `-link` and `.opt` files.
- **Incompatible:** `-target vax-dec-vms` refuses the options that are
  only for LLVM, which it ignored before.
- Fixed: a `-link` argument was cut to 255 characters.

## 0.9.0 (2026-10-24)

- **poc needs much less memory.** Compiling itself on VAX/VMS, it peaks
  at 15.5 MB of virtual memory instead of 103.7 MB, and takes half the
  time.

## 0.8.0 (2026-10-21)

- **VAX/VMS object files, written by poc itself** (`-vax-objects`, the
  default on VMS), with no assembly step. MACRO-32 remains, as
  `-vax-macro32`. Tracebacks name the procedure and source line, and
  with `-g` the VMS debugger works by the Oberon source.
- `-emit-macro32`, `-emit-vax-object` and `-emit-vax-image` may be given
  together.

## 0.7.0 (2026-10-17)

- **A back end for VAX/VMS 5.5-2**, `poc -target vax-dec-vms`, which
  writes MACRO-32. poc runs on VMS too, installed from two kits. The
  libraries `VMSDEF` and `VMSLIB` give programs VMS's own services, and
  the new VAX/VMS Guide describes it all.
- **`peaseblossom-vax`**, a new package, has the VAX's libraries, the
  kits and that guide.
- **Options after the file name now apply**; they were ignored.
- `SYSTEM.VAL(SYSTEM.ADDRESS, P)` is the address of an external
  procedure `P`.
- **`Directories`**, a new runtime module, for paths, directories and
  searches for files.

## 0.6.0 (2026-10-14)

- **Unsigned integer types** in `SYSTEM`: `CARD8`, `CARD16`, `CARD32`,
  `CARD64` and `CARD`. `Out`, `Err` and `OutStr` write them with `Card`
  and `CardHex`, and `In` and `InStr` read them with `Card`.
- **Changed: a `FOR` loop ends before a step past its final value.**
  After `FOR i := 1 TO 3`, `i` is 3, where it was 4, and a loop up to
  `MAX` of its type now ends.
- `make doc-all` makes the documents that the tarball leaves out.
- Fixed: a constant `REAL` expression was folded in double precision.
- Fixed: with `-trap-location`, some traps were reported at the index or
  the statement, not at the designator.
- Fixed: `-strict` was applied to the procedures of imported modules
  compiled from source.

## 0.5.0 (2026-10-09)

- **New packages** for OpenBSD amd64, NetBSD i386 and FreeBSD arm64.
- `SYSTEM.ADDRESS` and an integer type of its width can be assigned to
  each other.
- **A build reuses an object that is up to date**, judged by content.
  `-rebuild` reuses nothing.
- `-lto` works on 32-bit x86 NetBSD when poc runs there.
- When an import is missing, poc names the libraries that have the
  module for another target.
- Fixed: a module compiled alone (`-compile`) had no root table for the
  collector, so what only its pointers reached could be freed.
- Fixed: with `-trap-location`, a `WITH` that matched none of several
  guards was reported at its last guard.

## 0.4.1 (2026-10-06)

- Fixed: under `-OC`, `ORD` of a `SET` did not compile.

## 0.4.0 (2026-10-06)

- **A library records its `-link` arguments**, and a program that uses
  it is linked with them.
- **A module's foreign part may be C++**, `<Module>.cpp`.
- **`poc -help`** lists every command and option, and a mistyped one
  gets one line saying what is wrong.
- **The documents as HTML and PDF**, in the tarball; those of poc(1) and
  the guides are installed.
- Fixed: with `-g`, the conditions of an `IF` with an `ELSIF` had the
  wrong lines.

## 0.3.1 (2026-10-05)

- Fixed: `-install-library` over a copy that an older poc wrote
  complained, and left behind the files of modules since removed.

## 0.3.0 (2026-10-05)

- **Read-only parameters**, `PROCEDURE P(s-: ARRAY OF CHAR)`, which take
  any argument, constants included. `-strict` rejects them.
- **`OutStr` and `InStr`**, new runtime modules, do on strings what
  `Out` and `In` do.
- Fixed: a read-only variable imported from another module could be
  passed as a `VAR` argument.

## 0.2.0 (2026-10-04)

- **Record and array literals, and structured constants**:
  `p := Point{x := 1, y := 2}`, `CONST origin* = Point{x := 0, y := 0}`.
  `-strict` rejects them.
- Fixed: an exported external procedure could not be called from another
  module.
- Fixed: `-check` uses the word size of its target.
- Fixed: `-strict` rejected the interfaces of imported libraries.
- Fixed: a string literal may be any length, where it was cut at 255
  characters.

## 0.1.0 (2026-10-03)

- The first release: poc, an Oberon-2 compiler with an LLVM back end,
  which compiles itself. It implements the language of *The Programming
  Language Oberon-2* by H. Mössenböck and N. Wirth, with a few
  documented extensions.
