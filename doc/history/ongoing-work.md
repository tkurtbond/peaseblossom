# Ongoing work: fixed bugs and done enhancements

The items of `PLAN.md`'s "Ongoing" sections that are fixed or done,
moved here from `PLAN.md` on 2026-12-02 and since as each is finished,
with their numbers, under the same section headings. `PLAN.md` keeps a
line for each, so a reference such as "bug 37" or "implementation
enhancement 16" still leads here. Those finished while Phases 14-18
were current are in those phases' records, `doc/history/phases/`.

## Ongoing bug fixing

11. **[fixed] On the VAX, a program whose main module calls no `NEW`
    got no collector setup, even when a library module it uses
    allocates.** Found 2026-10-28 by poDateTime's VAX port, with 0.10.0:
    `TimeZones.FromFile`, from the prebuilt `podatetime` library, lost
    the zone it was building to a collection (an ACCVIO under `-OC`).
    The driver set `VaxCodeGenerator.withCollector`, which makes
    `<MAIN>_MAIN` call `GarbageCollectedHeap`'s initializer and
    `SetStackBase(FP)`, only when a module compiled in that run called
    `NEW`. A library module's `.sym` cannot say whether it does, so
    `stackBase` stayed 0 and no collection marked from the stack. Now a
    library's manifest says which of its modules allocate (`module
    <Module> <key> allocates`, else `-`: their generated code calls
    `GarbageCollectedHeap.Allocate`, by `NEW` or `SYSTEM.NEW`), and a
    library without it is refused ("rebuild it"). Both back ends use it
    (`Poc.NeedsCollector`), so LLVM's `AddRuntimeModules` no longer adds
    the collector to every program with a module from a library while a
    library has `GarbageCollectedHeap`: a program using only poc-rtl's
    `Out` now links without it. Fixture `vax-collector-library`:
    HOLDLIB's manifest, `MAIN_MAIN` from `-emit-macro32` and `-build`
    against a library that allocates and none against one that does not,
    and on the guest, objects held only by a local survive the
    collections the library forces (without the fix the run fails with
    `%X10000022`); the expected manifests of `llvm-cxx-part` (its
    `greeter` no longer needs `poc-rtl`), `llvm-libraries`,
    `llvm-using-modules`, `poc-object-files`, `vax-library`,
    `vax-library-object-files` and `vax-options-files`.

12. **[fixed] An import of a file that declares another module got a
    false error.** Found 2026-11-01, asking how module names and file
    names relate. A module is named by the identifier after `MODULE`,
    and an import finds `<Name>.Mod` or `<Name>.mod` by the name
    imported, so `IMPORT Named` of a `Named.Mod` holding `MODULE Other`
    can never work. poc said "unknown imported module: Named" and then
    "no Named.Mod, Named.mod or Named.sym in the current directory", of
    a directory that has that file. Now `RegenerateInterfaces` compares
    the two: "Named.Mod:1:1: error: this file declares module Other, so
    it cannot be imported as Named". A name differing only in case
    differs, which also gives this message where a case-insensitive
    file system finds the file for the wrong spelling. A file named on
    the command line, or a library's member, may still have any name:
    its outputs are named after its module. Fixture
    `poc-import-wrong-module`.

13. **[fixed] That failure left a `.sym` behind.** Found with 12: the
    file's interface was written before the import was found to fail,
    under the name the file declares, so the failed build above left an
    `Other.sym`, which no command had asked for and a later `IMPORT
    Other` would have read. The check of 12 comes first, so nothing
    is written. `poc-import-wrong-module` lists the `.sym` files after
    each failure.

14. **[fixed] Two tracked files differed only in case, so the repository
    would not check out on a case-insensitive file system.** Reported
    by a user on macOS, 2026-11-01:
    `test/conformance/vax-build/VAXCASE.mod` and `VaxCase.mod`, which
    `vax-build` compiles to show that two modules with the same VMS
    init symbol are refused. git showed one as modified from the start.
    The fixture now writes them, with `VaxBuildCase.mod`, into a
    directory it makes, and compares that part with `expected-case`.
    Where the second file would overwrite the first it says `SKIPPED:`
    and goes on, its `result` the same on every host.

15. **A function procedure can be called as a statement** [fixed]. Found
    2026-11-01 writing `semantic-reject-predeclared-val`: `VAL(CARDINAL,
    n)` alone as a statement was accepted, and so, in a probe, are
    `F()`, `F`, a procedure value's `pv()`, a type-bound `r.M()`,
    `ABS(n)`, `MAX(INTEGER)`, `ODD(n)` and `SYSTEM.VAL(LONGINT, n)`, in
    0.10.1 too. `poc -build` gives a program that throws the result away.
    The report keeps the two apart (section 10: a function procedure is
    activated by a function designator as a constituent of an expression,
    a proper one by a procedure call), and voc refuses it, err 55,
    "procedure call of a function". The check belongs in the checking
    of a call statement, for user and predeclared procedures both; it
    should say which procedure, and it needs a `semantic-reject-` fixture.
    voc's refusal keeps it out of `src/`, which Stage 0 compiles, but not
    out of what only poc compiles, so `rtl/llvm`, `rtl/vax` and the
    fixtures may have calls to correct. Fixed:
    `SemanticActions.CheckCallStatement` says "a function procedure cannot
    be called as a statement" and the name, for ordinary, external,
    type-bound and predeclared procedures and procedure values. `rtl/llvm`,
    `rtl/vax` and the VMS libraries had no such call, and one fixture did
    (`llvm-nested-basic`). Fixture `semantic-reject-function-statement`.

16. **An error found while writing a `.sym` leaves the file behind, and
    the compile carries on** [fixed]. Found 2026-11-01 with the refusals of the
    predeclared unsigned types (`exportedval.mod` in
    `semantic-reject-predeclared-val`): `ModuleInterface.Write` reports
    the error but still registers the file and returns TRUE, so `poc
    -compile` exits 1 with the `.sym`, `.ll` and `.o` written, and the
    `.sym` holds a line the error said could not be written. A later
    `IMPORT` would read it, as in 13. The older errors raised there
    (`ModuleInterface.PrintConstValue`) take the same path. `Write` should
    leave nothing behind and its callers stop, as they do for an error
    before it; the fixture should then list the files after each refusal.
    Fixed: after its dry passes `Write` makes one more with errors
    reported, and makes the file only if that found none; its three
    callers stop and say how many errors there were, for a module
    regenerated for an importer too. `poc -check` writes no interface, so
    it still passes a module whose interface would be refused, and
    `semantic-reject-predeclared-val` shows `-emit-interface`, `-build` and
    an importer's `-compile` leaving only the sources.

17. **`-compile` calls the file it was given an imported module** [fixed]. Found
    2026-11-01 with 16: an error in the command-line file itself, with
    nothing imported, prints `1 error(s) in imported module bad` and then
    `1 error(s)` under `poc -compile bad.mod`, where `-build` and `-check`
    print only `1 error(s)`. The file is checked through the code that
    regenerates an importer's modules (`RegenerateInterfaces` in
    `src/driver/Poc.Mod`), whose message assumes an importer. Only the
    message is wrong: the exit status is 1 and nothing is written.
    Fixed: `ReportImportedErrors` prints that line only for a module that is
    not named on the command line, so `-compile`, `-library` and the VAX's
    two say only the total for such a file, whoever imports it.
    `module-import-error-path` and `vax-module-name-length` show them.

18. **A string literal in an array index is never emitted** [fixed]. Found
    2026-11-06 by besm2_cg_po's tests (`~/Repos/RPG/Tools/besm2_cg_po`,
    `test/TestModel.Mod` and `test/TestWindow.Mod`), with 0.11.0
    (0c335b8). A string passed to a procedure called inside an index,
    `a[F("ab")] := 1` or `x := a[F("ab")]`, is referenced in the `.ll`
    but its constant is never defined, so clang refuses the module:
    "use of undefined value '@.str.IdxStr.L7.C7'", and `poc: build
    failed`. Under `-O2` and `-OC` both. The smallest program:

    ```
    MODULE IdxStr;
    VAR a: ARRAY 4 OF INTEGER;
    PROCEDURE F(s: ARRAY OF CHAR): INTEGER;
    BEGIN RETURN SHORT(LEN(s)) MOD 4
    END F;
    BEGIN
      a[F("ab")] := 1
    END IdxStr.
    ```

    (`poc -OC -o idx IdxStr.Mod`). The string literals are probably
    collected by a walk that does not go into an index's expression.
    Until it is fixed, besm2_cg_po computes the index into a variable
    first (`i := F("ab"); a[i] := 1`). It needs an `llvm-` fixture, and
    a look at the VAX back end for the same gap.
    Fixed (2026-11-06): the walk was
    `LLVMCodeGenerator.CollectStringConstants`, which went into a call's
    arguments but not a designator's selectors, an assignment's target,
    a call statement's procedure designator or a set constructor's
    elements; it now goes into all four (`CollectDesignatorStrings`,
    `CollectSetElements`), and so does the walk that allocates the stack
    slots of structured literals, which is the same one. The VAX back end
    never had the gap: the same program, run by `tools/vax-suite` from
    MACRO-32 and from objects under `-O2` and `-OC`, printed what it
    should while the host build still failed. Fixture
    `llvm-string-in-index` (`-O2` and `-OC`; the index on either side of
    `:=`, two-dimensional, of a field, of a local, in a set and in a call
    through a procedure variable), also in `test/vax-suite.list`.

19. **`vax-coroutines-asts` depends on how fast the guest runs** [fixed]. Found
    2026-11-14, in Tasks Phase 9's gate: with atla busy with `make check`
    and three hosts' copies, the objects way printed "collections during
    the run: 2" where the fixture expects "3 or more"; the macro32 way,
    and the rerun in the same `make check`, passed. The program stops
    after 200 batches of its 10 ms timer AST, about 2 s of the guest's
    clock, so how much the coroutines allocate in that time, and so how
    many collections run, follows from how fast SIMH runs. A likely fix:
    the main loop goes on until it has both its batches and 3 collections,
    so the count is a condition of the run's end, not of its speed.
    Seen again 2026-11-14 in Phase 10's gate, the objects way on atla,
    with a rerun that passed, and 2026-11-16 in bug 22's full run.
    Fixed 2026-11-16: the main loop goes on past its 200 batches until
    there have been 3 collections and 10 lists of the coroutines, but
    never past 2000 batches (about 20 s of the guest's clock), so that a
    run that can't get them still ends and prints its counts rather than
    hanging. The expected output is unchanged.

20. **TaskInput takes a failed mailbox read for the end of the input** [fixed].
    Found 2026-11-14, in Tasks Phase 12's `vax-tasks-examples`: a
    feeder's mailbox made with a maximum message of 64 bytes (`$CREMBX`)
    gave the spawned Clock "end of input" at its first read, before
    anything was written. TaskInput reads a mailbox by `$QIO` into its
    buffer of 512 bytes, the read fails, and `ReadRecord` sets `atEnd` on
    any failure but `SS$_BUFFEROVF`; the subprocess's DCL then read the
    commands meant for Clock, and its `STOP` ended the subprocess. With a
    maximum of 1024 (the fixture's fix) it works. A likely fix: read at
    most the mailbox's maximum message size (`DVI$_DEVBUFSIZ`, asked for
    with the device class), and make a failure other than the end of
    file an error, not the end. The status the read returns is still to
    be seen.
    Seen 2026-11-16, by a probe on the guest: a `$QIOW` read asking for
    more than a mailbox's largest message (512 or 65 of a 64-byte
    mailbox) fails at the call itself with SS$_MBTOOSML (412), IOSB
    untouched, and leaves the message queued, so a read of 64 then gets
    it; `$GETDVIW`'s DVI$_DEVBUFSIZ gives the 64, by name or by channel.
    Fixed the same day: `Choose` asks a mailbox for DVI$_DEVBUFSIZ, and
    `ReadRecord` reads at most that, or 512 if it is larger. Any other
    failure stays the end of the input, not an error: the interface has
    only `Done` to say so, and `rtl/llvm/TaskInput.Mod` takes an error
    for the end too. `vax-tasks-examples`' ClockFeeder makes its mailbox
    with 64-byte messages again, which is the regression test.

21. **[fixed] valgrind's memcheck can't follow a program's coroutines**. Found
    2026-11-15 by posockets (`~/Repos/Oberon/posockets`), Phase 4, with
    0.12.0 and valgrind 3.27.1 on Fedora 44 (x86-64): its `TestTasks`,
    twenty connections served by tasks in one program, gave memcheck's
    limit of 10,000,000 errors, and a program of two tasks that only
    `Tasks.Yield`, with nothing of posockets, gave 23 from 15 contexts.
    memcheck warns "client switching stacks?" at the switches, then
    reports uninitialised values and invalid reads on the coroutine
    stacks. `--max-stackframe` doesn't help. `CoroutinesNewStack`
    (`rtl/llvm/Coroutines.c`) `mmap`s each stack and doesn't tell
    valgrind it is one. A likely fix, not yet tried:
    `VALGRIND_STACK_REGISTER(low, high)` there and
    `VALGRIND_STACK_DEREGISTER` in `CoroutinesFreeStack`, from
    `<valgrind/valgrind.h>` (a few instructions when not under
    valgrind), behind `#ifdef` where the header may be missing. Until
    then posockets runs its task tests under `valgrind --tool=none
    --track-fds=yes`, for open descriptors only, so memcheck checks
    nothing a task runs. Analysed 2026-11-15
    (`doc/developer/coroutines-under-valgrind.md`): a switch between two
    neighbouring coroutine stacks is taken for a push or a pop;
    registering the stacks, tried, leaves 0 errors. The plan copies
    `valgrind.h` into `rtl/llvm` and keeps each stack's id in its
    descriptor. Fixed 2026-11-15 so, with the fixture
    `llvm-coroutines-valgrind` (0 errors from the two-task program,
    `Primes 50` and `Queens`; skipped where there is no valgrind).

22. **Tasks' deadlines on VAX/VMS move when the clock is set** [fixed]. Found
    2026-11-16, planning "Ongoing library enhancements" 7 with the user.
    `rtl/vax/TaskWaiting.Now` reads `$GETTIM`, the system clock, which
    on VMS 5.5-2 is local time, set with `$SETIME` at the changes of
    daylight saving time (on the user's production VAX, every night
    from a NIST time server). `Tasks` measures its deadlines and timers
    with `Now` (`rtl/vax/Tasks.Mod`), so when the clock is set back an
    hour a deadline comes an hour late, and set forward, an hour early;
    `Wait`'s own `$SETIMR` is a delta time and is not affected. The fix
    is poDateTime's (its Q8, `src/vax/TimePlatform.Mod`): read
    `EXE$GL_ABSTIM_TICS`, the 10 ms ticks since boot, through
    `SYS.STB`, counting its wraps every 497 days. How POCRTL, or a
    program using `Tasks`, gets linked with `SYS.STB` is part of the
    fix. A fixture can't set the guest's clock unprivileged, so it
    checks only that `Now` never decreases and follows elapsed time.
    Fixed 2026-11-16: `Now` reads the cell, declared as an external
    variable, and counts its wraps. `SYS.STB` comes by
    `-link 'SYS$SYSTEM:SYS.STB/SELECTIVE_SEARCH'`, with no change to the
    driver: given when `POCRTL` is built (the GNUmakefile, the kits,
    every fixture that builds its own), it is recorded in `POCRTL`'s
    manifest, so it reaches `POCRTL`'s own shareable link and every
    program and library linked against `POCRTL`; a program that takes
    `Tasks` from `rtl/vax`'s source names it beside
    `COROUTINESWITCH.OBJ` (the *VAX/VMS Guide*, "Tasks"). Only an
    image that refers to the cell takes a version dependency (checked
    by `ANALYZE/IMAGE`: a program linked with the line but not with
    `TaskWaiting` has an empty system version array; one using `Tasks`
    has `SYS$K_STABLE` 1.80 alone), so `POCRTL.EXE` and a program that
    links `TaskWaiting` must be linked again only if that category's
    major version changes. Without the line, the link fails on the undefined
    `EXE$GL_ABSTIM_TICS` (checked). `vax-tasks-time` checks that `Now`
    never goes back over 10000 reads, and moves within 20 ms of the
    system time over a 500 ms sleep.

23. **TaskInput on POSIX takes a read that EINTR interrupts for the end
    of the input** [fixed]. Found 2026-11-16, while weighing an error
    report for bug 20: `doc/developer/tasks.md` said `Platform`'s C
    retries a read that EINTR interrupts, but `PlatformRead` retries
    nothing (only `PlatformWrite` does), and `Fill` set `atEnd` on any
    failure, so a signal caught by a handler installed without
    `SA_RESTART`, arriving while the read blocked, ended the program's
    input for good. Unlikely, since the read follows a poll that found
    the descriptor readable, but possible if another process takes the
    data between them. Fixed the same day: `Fill` waits and reads again
    after EINTR. Checked with strace, which made the first read of
    standard input fail with EINTR: before, `input lines` printed only
    `end`; after, every line. `llvm-tasks-input` now makes that check
    where strace can inject faults, and skips it, saying so, elsewhere.
    VMS has no EINTR, so `rtl/vax/TaskInput.Mod` is unchanged.

24. **`Platform.GetClock`'s first call overruns a small task stack on
    NetBSD amd64 and OpenBSD i386** [fixed]. Found 2026-11-16, checking
    first for "Ongoing library enhancements" 7. `PlatformGetClock` calls
    `localtime`, and libc loads the local time zone on the first
    `localtime` or `gmtime` of the process (on NetBSD the UTC zone too,
    on `gmtime`), reading the zone file into buffers on the stack. Probes
    of one `GetClock` in a task of each size found that NetBSD amd64 and
    OpenBSD i386 need more than 32 KiB, and 48 KiB is enough; a 16 KiB
    task, the least, overran its guard page (SIGSEGV). It was the same as
    pogemini's `gmtime_r`. A `GetClock` on the main stack first avoided
    it. Fixed the same day: `CoroutinesNewStack` (`rtl/llvm/Coroutines.c`)
    calls `localtime` and `gmtime` once, before the first coroutine
    stack is made, so still on main's stack; later calls reuse what was
    loaded, unless `TZ` changes. The fixture `llvm-tasks-clock` calls
    `GetClock` first in a 16 KiB task, with the local zone and with
    `TZ=Europe/London`.

25. **`In.Int`, `In.LongInt`, `InStr.Int` and `InStr.LongInt` truncate a
    number too large for their variable and still set `Done`** [fixed]. Found
    2026-11-18, surveying the bindings' integer conversions
    (`doc/developer/sized-integers-and-cardinals-reviewd.md`). Each reads
    a `HUGEINT` and stores `SYSTEM.VAL(INTEGER, h)` or
    `SYSTEM.VAL(LONGINT, h)` (`rtl/llvm/In.Mod:118, 125`,
    `rtl/llvm/InStr.Mod:81, 90`, `rtl/vax/In.Mod:125, 132`). Under `-O2`,
    `In.Int(i)` reading `70000` gives `i = 4464` with `In.Done` TRUE
    (reproduced on atla). A value that does not fit should leave
    `Done` FALSE, as a malformed number does. Fixed 2026-11-18, in both
    back ends' `In` and `InStr`: a number outside the variable's range is
    Done FALSE, value 0, as one that is not a number; `In` has read past
    it, `InStr` leaves `pos` where it was. This was a documented choice,
    voc's (`In.Mod`'s list of differences said Int and LongInt keep the
    low bits); the list now says poc's differ. `llvm-in-extra` checks
    `In` under `-O2`, `llvm-instr` `InStr` under both models, and their
    VAX twins the same on the guest.

26. **`Files` on 32-bit targets truncates a seek position of 2^32 or
    more, so it seeks to the wrong place** [fixed]. Found 2026-11-18, in the same
    survey; from the code, not yet reproduced (it needs an i386 host and
    a file over 4 GiB). `Files.PositionStream`
    (`rtl/llvm/Files.Mod:262`) passes `SYSTEM.VAL(SYSTEM.ADDRESS,
    position)` to `fseek`, whose offset is a C `long`: under `-OC` on
    i386 a 64-bit `LONGINT` position is cut to 32 bits, so position
    2^32 + k seeks to k, and one from 2^31 is a negative offset (a
    "seek failed" trap). A file's length is capped at `MAX(LONGINT)`,
    not `MAX(SYSTEM.ADDRESS)`. Either `fseeko`/`ftello` with a 64-bit
    `off_t` through `Files.c`, or a check that fails a position above
    what `long` holds. Fixed 2026-11-18 with the check: `PositionStream`
    fails ("seek failed") a position above the largest word, so a file
    is limited to what both a `LONGINT` and a `long` hold, as `Files`'
    header now says (`OpenOld` already refused a longer file, whose
    `ftell` fails). Large files on 32-bit systems would need
    `fseeko`/`ftello` and, on Linux, `_FILE_OFFSET_BITS=64` for `fopen`
    and `fwrite` too; not done. Not reproduced, for the reason above.

27. **`MAX(SYSTEM.ADDRESS)` and `MIN(SYSTEM.ADDRESS)` are refused** ("MAX/MIN
    requires a basic type or SET") [fixed]. Found 2026-11-18, fixing bug 26.
    `AGENTS.md` makes `ADDRESS` an integer type, and `MAX`/`MIN` take
    `SYSTEM.CARDn`, `SYSTEM.INTn` and even `SYSTEM.CARD`, as wide as
    `ADDRESS` (checked), but not `ADDRESS` itself.
    `GarbageCollectedHeap` and now `Files` compute it in their module
    bodies by doubling until the value wraps.
    - Fixed (2026-11-18): `ConstantEvaluator.MaxMinBound` gives `ADDRESS`
      the bounds of a signed integer of the target's word size (`2^31 - 1`
      and `-2^31` on 32-bit LLVM targets and the VAX, `2^63 - 1` and
      `-2^63` on 64-bit), typed `ADDRESS`, folded and exported as any other
      `MAX`/`MIN`. The fixture `llvm-max-min-address` checks them on the
      host against the doubled bounds, through a `.sym`, and as the 32-bit
      and 64-bit targets write them; `vax-max-min-address` as the VAX
      writes them (apart, since `make check-opt2` gives poc `-opt 2`,
      which the VAX target refuses).
    - Still to do (the user, 2026-11-18): `GarbageCollectedHeap`
      (`rtl/llvm`, `rtl/vax`) and `rtl/llvm/Files.Mod` keep the doubling
      for now, so that a released poc without this fix (a `BOOTSTRAP_POC`,
      or an installed poc on the VAX guest) still compiles them; their
      comments say so. Once a release has this fix, replace the doubling
      with `MIN(SYSTEM.ADDRESS)` and `MAX(SYSTEM.ADDRESS)`.

28. **The collector frees an object of a record with no fields while it
    is still reachable, on 64-bit targets** [fixed]. Found 2026-11-18 by
    pogeminilib (`~/Repos/Oberon/pogeminilib`, its PLAN.md, Phase 4),
    with 0.14.0 under `-OC` on Fedora 44 (x86-64): an abstract
    `Waiter`, an extension of an empty record held in a global, was
    swept, and a later method call on it crashed. `Allocate`
    (`rtl/llvm/GarbageCollectedHeap.Mod`) takes a `dataSize` of 0, and
    `BlockBytesFor(0)` is the two header words alone, `2 * word`: 16 on
    a 64-bit target, exactly one granule. The data address, block + 2
    words, is then the next block's start, so `MarkCandidate`'s
    `FindBlock` finds that block for it and marks it, and the empty
    object's own block stays unmarked and is swept. On a 32-bit target
    the words are 8 bytes, rounded up to the 16-byte granule, so the
    address stays inside its block (from the code; not run on i386).
    Shown by
    this program: after the collections the empty record's header
    reads free (64), the one-field record's in use (34), and `e.Hi()`
    segfaults:

    ```
    MODULE RD;
    IMPORT SYSTEM, Out;
    TYPE E = POINTER TO ED; ED = RECORD END;
      F = POINTER TO FD; FD = RECORD x: LONGINT END;
    VAR e: E; f: F; i: LONGINT; c: POINTER TO ARRAY OF CHAR; h: SYSTEM.ADDRESS;
    PROCEDURE (e: E) Hi(): INTEGER; BEGIN RETURN 1 END Hi;
    BEGIN
      NEW(e); NEW(f);
      FOR i := 1 TO 200 DO NEW(c, 300000) END; c := NIL;
      SYSTEM.GET(SYSTEM.VAL(SYSTEM.ADDRESS, e) - 16, h); Out.Int(h, 0); Out.Ln;
      SYSTEM.GET(SYSTEM.VAL(SYSTEM.ADDRESS, f) - 16, h); Out.Int(h, 0); Out.Ln;
      Out.Int(e.Hi(), 0); Out.Ln
    END RD.
    ```

    pogeminilib works round it with a field in the empty record.
    - Fixed (2026-11-18): `Allocate` gives a `dataSize` of 0 one byte,
      so every object's data address lies inside its own block (16 more
      bytes per empty object on 64-bit, nothing on 32-bit), and
      `TraceBlock` no longer looks up a NIL pointer field. Fixture
      `llvm-gc-empty-record`. `doc/developer/collector-empty-records.md`
      has the analysis, the other fixes tried, and their costs in time
      and memory: poc itself allocates no empty objects, and marking
      runs 2.6% fewer instructions.

29. **`tools/bench/gc-compare.sh`'s poc-ir workload stops at once**
    [fixed]. Found
    2026-11-18 measuring bug 28's fix: its import path is
    `src/front`, `src/back/llvm` and `rtl/llvm` only, so poc cannot find
    the VAX back end's modules (`src/back/vax`, `src/back/vax/host`) or
    `src/driver`, `src/driver/llvm` and `build/gen`, emits nothing, and
    the script, under `set -e`, ends after printing gcbench's rows with
    no message. It should use the same import path as
    `tools/bootstrap/stage1`, with `-clear-library-path
    -clear-import-path`.
    - Fixed (2026-11-18): the workload uses `tools/bootstrap/stage1`'s
      import path (the directories the old tree has), and
      `-clear-library-path -clear-import-path` where the tree's poc has
      them, for gcbench too. A failure is reported with the end of
      poc's output. The IR is compared without the lines that name
      interface keys (`-key.`), which hash `.sym` files whose layout
      differs between versions of poc while the code is the same.

30. **Three stray tokens before `MODULE` crash poc with a NIL pointer
    dereference** [fixed]. Found 2026-11-19, with 0.14.0 (a410135) on
    x86_64, researching UTF-8 support: a source file that starts with a
    UTF-8 byte order mark (`EF BB BF`) crashes poc. The bytes need not
    be invalid: any three tokens, or invalid characters, before `MODULE`
    do it (`###`, `)))`, `# # #`, the three BOM bytes, and the same
    followed by a newline). One or two (`##`, `EF`, `EF BB`) give
    ordinary errors and exit status 1. The smallest program:

    ```
    ###MODULE B; END B.
    ```

    `poc -check` (or `-compile`) prints the parse errors, then dies,
    with exit status 4:

    ```
    C.Mod:1:1: error: expected 'MODULE'
    C.Mod:1:2: error: expected an identifier
    C.Mod:1:3: error: expected ';'
    C.Mod:1:4: error: expected 'END'
    C.Mod:1:12: error: expected '.'
    NIL pointer dereference
    ```

    Whether poc should skip a leading BOM is a separate question, taken
    up in the UTF-8 research
    (`~/Repos/Oberon/pounicode/docs/developer/adding-utf8-reading-to-poc.md`).
    - Cause: the stray tokens are not the point. The parser takes the
      three as `MODULE`, the module's name and `;`; the name, not an
      identifier, is NIL after `ExpectIdent` reports it, and the `END
      B` that follows does name one. `Parser.ReportEndName`, comparing
      the two, gave up only when the END's name was NIL and dereferenced
      the block's. `MODULE 1; END B.` and `MODULE B; PROCEDURE 1; END
      P; END B.` crash the same way, with no stray tokens. One or two
      stray tokens shift the parse so that the END has no name.
    - Fixed (2026-11-19): `ReportEndName` reports nothing when either
      name is missing; `ExpectIdent` has reported the error. Fixture
      `parser-reject-unnamed-end` has the module, the procedure, `###`
      and the byte order mark.

31. **The VAX back end refuses a structured constant indexed with a
    variable** [fixed]. Found 2026-11-19, with 0.14.0 (a410135), by
    another session: `squares[i]`, with `CONST squares = Squares{0, 1,
    4, 9}` and `i` a variable, gives "the VAX backend cannot lower this
    yet: this designator as a value"; so do `points[i].x`,
    `named.values[i]` and `grid[i]` passed to an open array. A
    constant index works, since the front end folds it, and the LLVM
    back end takes them all: it addresses the constant's private global
    as a variable (`LLVMCodeGenerator`, "Structured constants"). The VAX
    back end has the storage too, `L_CONST_<n>` in `POC_CONST`
    (`StructuredOperand`, 2026-10-11), but used it only to copy the
    whole constant or pass its address: `Designator` took only a
    variable's name, and `Locate`, which applies the selectors, started
    from `Variable(obj)`.
    - Fixed (2026-11-19): `Locate` starts from `StructuredOperand` for a
      record or array constant, and `Designator` passes such a constant
      with selectors to it, so its elements and fields are selected as a
      variable's are, index checks included. Fixture
      `vax-structured-constant-index` (its `expected-vax.mar` reviewed
      by the user, 2026-11-19), its program in `test/vax-suite.list`
      under `-O2` and `-OC`; `vax-macro32-backend.md` says so.

32. **The LLVM back end does not fold a selector on a structured constant
    in a statement** [fixed].
    Found 2026-11-19, with 0.14.0 (a410135) on x86_64, testing
    re-exported structured constants ("Ongoing implementation
    enhancements", 14). `squares[2]`, with `CONST squares = Squares{0,
    1, 4, 9}`, and `o.y`, with `CONST o = M3.Point{x := 5, y := 6}`, in
    a statement are loads from the module's private copy
    (`@L.-const.<n>`), with a run-time index check on constants
    (`icmp sge i8 1, 0`, `icmp slt i8 1, 2`), not the constants 4 and 6.
    The same with an imported constant (`M3.origin.x`,
    `M3.identity[1,1]`) and a re-exported one (`M2.origin.x`, M2
    declaring `origin* = M3.origin`). In a constant declaration it is
    folded: `CONST ox = M3.origin.x` is 0.
    - The language says they are constants:
      `doc/developer/record-and-array-literals.md` makes a selector of a
      structured constant, with constant indexes, a constant expression,
      folded like any other, and says the importer folds `M.Origin.x`.
      The front end does: `ConstantEvaluator.IsConstantExpr` is TRUE of
      `squares[2]` and `o.y`, and `Evaluate` gives 4 and 6.
    - The VAX back end folds them already (checked 2026-11-19):
      `VaxCodeGenerator`'s expression code asks `IsConstantExpr` of every
      expression first, so `i := squares[2]` is `MOVW #4, ...` and `o.y`
      is pushed as `#6`, with no `L_CONST_<n>`.
    - The LLVM back end does not: `GenerateExpr`
      (`src/back/llvm/LLVMCodeGenerator.Mod`) folds only unary, binary
      and set expressions and some calls, through
      `GenerateFoldedInteger`, and only to an integer or a set; a
      designator goes to `GenerateDesignatorValue`, which addresses the
      constant's global.
    - The cost: a copy of the constant in every module that selects from
      it, even when every selector is constant, and the checks and loads
      at `-O0` (LLVM folds them when optimizing, the global being
      constant and its initializer known).
    - To fix, in the LLVM back end only: in `GenerateExpr`'s designator
      branch, a designator with selectors that `IsConstantExpr` says is
      constant, and whose type is not a record or an array
      (`identity[1]` still needs the global), is emitted as its folded
      value, as on the VAX: of any basic type, not only an integer or a
      set (a `REAL`, `CHAR` or `BOOLEAN` field too), so no copy is made
      unless the constant is passed, selected whole or indexed with a
      variable. A fixture: a local, an imported and a re-exported
      constant, a record field of each basic type, a one- and a
      two-dimensional index, with the IR showing no `-const.` global and
      no index check; the VAX fixture `vax-structured-constant-index`
      already covers a variable index there.
    - Fixed (2026-11-19): `GenerateFoldedSelection`, called from
      `GenerateExpr`'s designator branch, emits such a selection with
      `EmitConstantValue` when `IsConstantExpr` says it is constant and
      its value is neither a record nor an array. Fixture
      `llvm-structured-constant-selection` (a local, an imported and a
      re-exported constant; a field of each basic type; one- and
      two-dimensional indexes) checks the values and that the folding
      procedure's IR has no `-const.` global and no index check, while
      a whole row, a whole field array and a variable index still use
      the copy.

33. **`vax-asts-heap` can count too few collections** [fixed]. Found
    2026-11-20, in the 0.15.0 gate on atla (`tools/check-hosts`): the
    objects build's run of `AstHeap` printed "collections during the
    run: 2" for the expected "3 or more", twice in `guest-run.com`; the
    fixture passed when rerun alone. How many collections come depends
    on where the 10 ms timer AST falls among the main line's `NEW`s (4
    to 6 seen when it was written), so the count says nothing wrong; the
    program's own checks (bad batches, bad lists) were 0. To fix: have
    the main line run until a number of collections has happened (with a
    limit of passes), or ask for "1 or more", which still shows
    collections while ASTs allocate. Fixed: the main line goes on past
    its 200 batches until 3 collections have happened
    (`collectionsWanted`), but never past 2000 batches (`batchLimit`,
    about 20 s), so the count no longer depends on how fast the guest
    runs. `make test-vax-asts` (each of its five fixtures 20 times)
    passed.

34. **[fixed] A module that declares `GarbageCollectedHeap.Allocate` as
    an external and also allocates gets it declared twice in its `.ll`**.
    Found 2026-11-30, making `llvm-gc-collect` call the allocator
    through such an external ("Ongoing implementation enhancements", 15,
    which puts `Allocate` in `GarbageCollectedHeap.c`; the module then
    declares it as an exported external, so a module can also import it):
    `LLVMCodeGenerator`'s final `declare` of the allocator asked
    `HasDeclaredExternal` for `"@GarbageCollectedHeap.Allocate"`, but
    the externals are recorded by their linkage names, without the `@`,
    so it never matched and clang refused the second `declare`. Fixed by
    asking for the name without `@`; `llvm-gc-collect`, built for x86_64
    and for i686 (`llvm-i686-runtime`), is its test.

35. **[fixed] On VAX/VMS, a fault or `LIB$STOP` loses the line Out is
    keeping when the program has written nothing to SYS$OUTPUT yet**. Found
    2026-11-30, running `llvm-heap-exhausted` on the guest ("Ongoing
    implementation enhancements", 15): `Out.String("before ")` and then
    `LIB$STOP` printed VMS's message and traceback, in the SYS$OUTPUT
    file and the SYS$ERROR one, and no "before ". The exit handler
    (`POC_LINES_EXIT`) runs, but VMS's traceback has opened SYS$OUTPUT
    first, and the line it writes is lost: the file has one version, the
    traceback's. After a whole line has been written, the kept line does
    come out, after the traceback, which then goes to SYS$ERROR only (a
    guest probe, cases 0 to 3, with and without the heap). Item 15's
    `OutOfMemory` writes the lines first (`POC_WRITE_LINES`). Any other
    severe condition still loses the line: a fault (`FLTOVF_F` in
    `llvm-entier-trap`'s case 5, whose `expected-vax` note records the
    traceback's place) or a `LIB$STOP` in a program's or VMS's own
    code.

    Proposals (2026-12-01, for the user's approval; nothing built yet):

    - **The likely cause.** In the suite SYS$OUTPUT is a disk file
      (`DEFINE/USER_MODE SYS$OUTPUT <run>.OUT`), not a process-permanent
      file. On its first call `LIB$PUT_OUTPUT` opens the existing file at
      its end, or creates one (VMS 5.0 LIB$ manual, LIB-311), and VMS's
      traceback opens SYS$OUTPUT too (Internals and Data Structures 5.2,
      5.7.1). Whichever opens it first keeps it open for writing until
      the image's rundown, and the other's open fails: the traceback
      first loses the exit handler's line (this bug), Out first sends
      the traceback to SYS$ERROR only (the probe's cases after a whole
      line, and `expected-vax-entiertrap-8.out`'s note). A terminal,
      process-permanent, should then lose nothing.
    - **Proposal 1: confirm it.** A guest probe, with a copy of
      `PocRtl.mar` whose `POC_LINES_EXIT` writes `LIB$PUT_OUTPUT`'s
      status to SYS$ERROR, run with SYS$OUTPUT a file defined
      `/USER_MODE` and with it a command procedure's `/OUTPUT=` log
      (process-permanent). Expected: a file-locked status (`RMS$_FLK`)
      in the first, the line kept in the second.

      Run 2026-12-01, confirmed: a program writes "before " and divides
      a `REAL` by zero (`FLTDIV_F`). With SYS$OUTPUT a file defined
      `/USER_MODE`, the exit handler's `LIB$PUT_OUTPUT` returned
      `%X0001828A`, `RMS$_FLK`, and the file held only the message and
      traceback. With SYS$OUTPUT the procedure's `/OUTPUT=` log, it
      returned `%X00000001`, and "before " came out, after the
      traceback. The cause above is the cause. Proposals 2 and 3
      approved by the user 2026-12-02.
    - **Proposal 2: the fix, a handler in `<MAIN>_MAIN`'s frame.**
      `POC_LINES_HANDLER`, in `PocRtl.mar`, calls `POC_WRITE_LINES` for a
      condition of severity severe (4) other than `SS$_UNWIND`, and
      always returns `SS$_RESIGNAL`, so VMS's message and traceback stay
      as they are, and the kept line comes out before them, in its
      place. Severe only: `LIB$STOP` forces every condition to severe
      before calling each handler (LIB$ manual, LIB-395), a fault such as
      `FLTDIV_F` or an access violation is severe, and a warning or
      error continues, so writing then would split the line. The code
      generator puts `MOVAB G^POC_LINES_HANDLER, (FP)` first in
      `<MAIN>_MAIN` (7 bytes in every program). The module body runs in
      `<MAIN>_INIT`'s frame, so a handler the program establishes there
      (`Conditions.Establish`) is offered the condition first; a
      condition in an AST searches the frames the AST interrupted, so it
      reaches this one too. The proposal had `CoroutineSwitch.mar` set
      the same handler in each new stack's first frame, thinking a
      coroutine's frames end at `POC_COROUTINE_START`; built otherwise, a
      coroutine needs nothing of its own. `Coroutines.Init` gives each new
      stack a first frame whose saved FP is the main stack's base,
      `GarbageCollectedHeap.StackBase()`, the frame of `<MAIN>_MAIN`, so
      the search goes on from a coroutine's frames into main's and finds
      the handler there (which covers `Tasks`); and the frame the proposal
      meant is gone by `RET` before `POC_COROUTINE_START` runs. Seen on the
      guest: a fault in a coroutine keeps its line, and the traceback
      names the coroutine's body, `COROUTINES` and `COROUTINESWITCH`.
      `OutOfMemory`'s own `POC_WRITE_LINES` stays; the handler's call
      then writes nothing. All 68 main modules' `expected-vax*.mar`, and
      their `.image` files (MACRO's, by `tools/vax-macro-image`, which
      poc's objects match), changed, and were approved by the user
      2026-12-02.
    - **Proposal 3: a fallback.** When `POC_LINES_EXIT`'s write of Out's
      line fails, it writes the line to SYS$ERROR instead, so no line is
      lost silently (its status is now ignored). Seen on the guest, with
      SYS$OUTPUT a file in a directory that does not exist: the line came
      out in the SYS$ERROR file.
    - **The fixture, `vax-kept-line`** (approved by the user 2026-12-02):
      `KeptLine.mod` writes "before " and then, by its argument, ends
      normally (0), faults in its body (1), calls `LIB$STOP` (2), faults
      in a coroutine (3) or signals a warning and goes on (4); built by
      `poc -build`, run on the guest with SYS$OUTPUT and SYS$ERROR two
      files, every version of each shown, and last case 0 with SYS$OUTPUT
      in a directory that does not exist. Cases 0 to 3 keep the line in
      SYS$OUTPUT, before the traceback, which goes to SYS$ERROR; the last
      run writes it to SYS$ERROR. Case 4 loses all of Out's output, the
      kept line and the line after it: bug 40. `make test-vax` passed
      2026-12-02, 696 runs, none failed.
    - **Considered and rejected.** `POC_LINES_REGISTER` opening SYS$OUTPUT
      at once: it needs a RMS stream of poc's own in place of
      `LIB$PUT_OUTPUT`, which would clash with a program's own calls of
      it, and the traceback would go to SYS$ERROR only in every program
      using Out, changing many expected files. A `LIB$INITIALIZE`
      routine establishing the handler: the 5.0 LIB$ manual (chapter 7)
      discourages it, and its psect must be in the main image, not the
      POCRTL shareable one. `$SETEXV`: the primary and secondary vectors
      are called before the program's own handlers, and the last-chance
      one is never reached, since the catch-all handler exits first.

    Fixed as proposed (2 and 3): `POC_LINES_HANDLER` and
    `POC_LINES_EXIT`'s fallback in `rtl/vax/PocRtl.mar`, the `MOVAB` in
    `VaxCodeGenerator.Mod`, `doc/developer/vax-macro32-backend.md`
    section 6. `tools/vax-runtime-stub.mar`, which the guest fixtures
    link in place of the runtime, has the handler too, writing only once
    `POC_LINES_REGISTER` has kept the lines (a program without Out has
    none). The new `.MAR` lines move the line numbers in the fixtures'
    debugger scripts and logs (`.dbg`, `.log`) and in the VAX/VMS Guide's
    `faultdebug` session, and the object dumps (`.records`) and
    `vax-library`'s count of universal symbols (693) change; all
    approved by the user 2026-12-02. The gate passed on atla, cymoril,
    artos and alerik (560 fixtures each, check-opt2 on atla), but for
    `vax-tasks-terminal` on atla in `make check`, a tick 1.4 s late on
    the busy guest, which passed in check-opt2 and again alone.

36. **`llvm-gc-collect` traps 11 on arm64** [fixed]. Found 2026-11-30
    by rackhir's run of `b41e4f9` (item 15 of "Ongoing implementation
    enhancements"): section 6 fills the heap with a list, lets it go and
    collects, but `Churn`'s first `NEW` trapped 11. The module body kept
    the list's head in a callee-saved register (x25) that nothing
    cleared, so the conservative collector still found the whole list
    and the heap stayed full. A fault of the test, not of the collector:
    section 6 now unlinks the list (`Unlink`) before letting it go, so a
    stale word anywhere keeps one node alive. Passed on atla and rackhir.

37. **Fixtures write, or look for, files that differ only in case.** [fixed]
    Found 2026-12-01 when the user asked for `AGENTS.md`'s rule "File
    names that differ only in case" (a user on macOS, as bug 14). No
    tracked paths collide, but on a case-insensitive file system:
    `llvm-coroutines-c-callback` writes `callback.o`/`.ll` beside
    `part/Callback.Mod`'s `Callback.o`/`.ll`, and its `IMPORT Callback`
    finds `callback.mod` first, since poc tries the current directory
    before the import path (`ModuleInterface.OpenFound`);
    `llvm-i686-runtime` writes `llvm-trees-dispatch`'s `trees.o` and
    `llvm-trees-strings`' `Trees.o` into one directory; and seven
    programs import the runtime module they are named like, so would
    find themselves: `coroutines.mod`, `instr.mod`, `oberon.mod`,
    `outstr.mod`, `llvm-reals-module`'s `reals.mod`, `tasks.mod` and
    `texts.mod`. Three more are named like `Reals` without importing it
    (`llvm-reals` and both `module-interface-real-*`), which the rule
    forbids too. Fixed: renamed `CallbackUse.mod`,
    `treesdispatch.mod`, `CoroutinesUse.mod`, `InStrUse.mod`,
    `OberonUse.mod`, `OutStrUse.mod`, `RealsUse.mod`, `TasksUse.mod`,
    `TextsUse.mod`, `realarithmetic.mod` and `realconstants.mod`,
    with their `MODULE` lines, `test.sh`, `llvm-i686-runtime/test.sh`,
    `test/vax-suite.list` and the expected `.sym` text; the VAX
    fixtures that copied five of them under the `…Use` names with `sed`
    now copy them with `cp` (`vax-outstr`'s `awk` keeps its other
    changes). New with it: `tools/check-file-names`,
    run by `make check` and `check-stage1` (it skips a tree with no
    `.git`, as on the hosts), fails on tracked or untracked paths that
    differ only in case and on a module's file named like a runtime
    module but for case; before the renames it named the ten programs.
    Passed on atla (`VAX_GUEST=skip`), cymoril, artos and alerik; the
    five `vax-*` fixtures that copy the programs passed on the guest.

38. **An import cycle among source modules is reported as an unknown
    module.** [fixed] Found 2026-12-01, from `000-todo.org`, with 0.15.0 on
    x86_64. With `A.Mod` importing `B` and `B.Mod` importing `A`, `poc
    -build A.Mod` says "A.Mod:1:18: error: unknown imported module: B",
    a note that there is no `B.Mod` in the current directory, where
    there is one, and "1 error(s) in imported module A", though A is
    the command line's module. A cycle of three is the same, and so
    are `-emit-*` and `-library L A.Mod B.Mod C.Mod` (which names C's
    import of A). `-check` and `-emit-interface`, which read only
    `.sym` files, are right to say there is no `B.sym`. The cause: the
    driver's `RegenerateInterfaces` keeps a `visited` list so that a
    diamond import is done once, but it does not tell a module still in
    progress from one done, and the command line's module is never in
    it. So B's import of A reads `A.Mod` as an import, A's import of B
    finds B visited and returns with no `B.sym`, and checking A finds
    no B. The checker has "cyclic module import" for `.sym` files
    (`SemanticActions.ResolveImport`), but the driver never gets there.
    - Proposal: each `VisitedModule` records whether it is done, the
      command line's module (and each `-library` member as it starts)
      is put on the list in progress, and before an import is followed
      one still in progress is the error "cyclic module import: A
      imports B, which imports A" at that import, the chain read off
      the entries in progress (they are the path being followed). The
      summary then names the module as the others do. Fixture
      `semantic-reject-import-cycle`: cycles of one (the existing
      "must not import itself"), two and three, by `-build` and
      `-library`; on the VAX target too, as the driver is shared.
    Fixed as proposed (`2e73d9e`, the merge of `155c0fe`):
    `VisitedModuleDesc.done`, and `ImportCycle` and `AppendCyclePath`
    in `Poc.Mod`'s `RegenerateInterfaces`. The new fixture
    `semantic-reject-import-cycle` is in `VAX_TARGET_TESTS`, since its
    `-target vax-dec-vms` case refuses `check-opt2`'s `-opt`. Passed on
    atla (`make check`, `check-opt2`), cymoril, artos and alerik; by
    hand also `-compile`, `-emit-llvm-ir`, and the VAX target's
    `-compile` and `-library` of a cycle.

39. **[fixed] `-build` ignores a file after the program's file that it does not
    take.** Found 2026-12-02. `CollectBuildFiles` (`src/driver/Poc.Mod`)
    takes `.obj`, `.opt` and `.cld` files, and for the LLVM back end a `.o`
    with no `.sym` beside it, and has no `ELSE`: anything else is skipped
    without a word, even a file that does not exist. `poc -build hello.mod
    helper.c`, `poc -build hello.mod nosuchfile.c` and `poc -build
    hello.mod Other.mod` each build `Hello` alone, with status 0. A C file
    is a module's part only as `<M>.c` beside `<M>.Mod`, and a second
    module is compiled only if the first imports it, so each was most
    likely a mistake that should have been reported. `-compile` and
    `-library` read such a file as a module's source and report its
    syntax errors (a `.c` gets "expected 'MODULE'"). Wider than `-build`:
    every one-file command (a file alone, `-build`, `-check`,
    `-emit-llvm-ir`, the `-dump-` and `-emit-` commands, `-show-interface`)
    collects what follows its file the same way and drops what it does not
    take: `poc -check hello.mod nosuch.c` and `poc -emit-llvm-ir hello.mod
    nosuch.c` say nothing of it, and the VAX's `-build` drops a `.o`.
    Decided with the user 2026-12-02: (1) after a one-file command's file,
    any argument not of a kind that command takes is an error naming the
    file and the kinds it takes (a missing file, a second source, a
    `.sym`, a `.o` for vax-dec-vms, which names `.obj`); (2) a second file
    holding a module adds that `-build` compiles a program's imports
    itself and `-compile` takes several; (3) a `.c` or `.cpp` given to any
    command, `-compile` and `-library` too, gets its own message: a
    module's C part is not named on the command line, poc compiles `<M>.c`
    found beside `<M>.Mod`; (4) poc(1) gets the table below; (5) a fixture
    with each case, on both targets. Before committing, the user's
    projects' makefiles (`~/Repos/Oberon`) are searched for a poc command
    given a file it would now refuse. The table goes under poc(1)'s
    description of *file*: what poc does with a file by its extension, for
    each command. Today that is told command by command
    (`.o` under `-build` and `-library`, `.sym` under `-compile`, `.cld`,
    `.obj`, `.opt` and `.mar` under vax-dec-vms, `.opt` under `-link`, C
    parts under FILES), and that any other file is read as a module's
    source only follows from "A *file* is a module's source".
    Fixed as decided: in `src/driver/Poc.Mod`, `CollectBuildFiles`
    ends in `NotTakenAfterFile`, which names the file and what the
    command takes after its file (a build for vax-dec-vms: `.cld`,
    `.obj` and `.opt`; an LLVM build: `.o` that poc did not compile;
    any other command: one file, a module's source) and, when
    `HoldsModule` finds the file's text starts with `MODULE` (after
    blanks and comments; never a `.sym`), adds that poc finds a module's
    imports itself through the import path and that `-compile` takes
    several. `IsCFile` and `NotForCFiles` refuse a `.c` or `.cpp` before
    anything else, given alone, after a one-file command's file, or to
    `-compile` and `-library` (`ReadMembers`): a module's part in C or
    C++ is not named, poc compiles the `<Module>.c` or `<Module>.cpp`
    beside `<Module>.Mod`; for vax-dec-vms, poc compiles no C. poc(1)'s
    description of *file* has the table of file kinds by ending and
    command. New fixtures `poc-file-arguments` (the LLVM back end, ending
    with the program built and run) and `vax-file-arguments` (the VAX
    target, no guest), each case refused with status 1. The user's
    projects' makefiles in `~/Repos/Oberon` and `~/Repos/RPG/Tools`
    give poc no file it now refuses; one fixture did,
    `llvm-predeclared-cardinal-import`, which named its program's
    imports after it and now leaves poc to find them.

40. **[fixed] On VAX/VMS, after a warning's or an error's traceback, every
    line Out writes is lost when SYS$OUTPUT is a file it had not opened
    yet.**
    Found 2026-12-02 by `vax-kept-line`'s case 4 (bug 35): `Out.String
    ("before ")`, `LIB$SIGNAL` of `SS$_ENDOFFILE`, a warning, then
    `Out.String("after"); Out.Ln`. The program goes on and ends with
    status 1, but the SYS$OUTPUT file has one version, holding only the
    warning's message and traceback, as the SYS$ERROR one does; "before
    after" is nowhere. The cause is bug 35's: VMS's traceback opens
    SYS$OUTPUT first and keeps it until the image's rundown, so each later
    `LIB$PUT_OUTPUT` of `POC_PUT_LINE` fails with `RMS$_FLK`, and Out
    ignores the status. Bug 35's handler writes only on a severe
    condition, since a warning or error continues and writing then would
    split the line; a terminal, process-permanent, loses nothing. The
    fixture's expected output records the loss, so a fix shows as a
    change to it. Decided with the user 2026-12-02 (A, of three):
    `POC_PUT_LINE` writes a line to SYS$ERROR when its write to
    SYS$OUTPUT fails, as `POC_LINES_EXIT` now does (bug 35, proposal 3),
    and after the first failure writes every later line there at once,
    without trying SYS$OUTPUT again (sticky), so that each line does not
    cost a failed open: nothing is lost, the lines stay whole and in
    order, though after such a traceback they land in the other stream;
    nothing changes until a write fails. Case 4's expected output then
    shows "before after" in the SYS$ERROR file after the traceback. First
    a guest probe confirms that the failing status here is `RMS$_FLK`, as
    for a severe condition. Rejected: B, the handler writing the kept
    line on every condition so that Out opens SYS$OUTPUT first, which
    splits the line, or writes a stray empty record when none is kept;
    C, Out opening SYS$OUTPUT itself when it starts, as bug 35 rejected.

    The probe, 2026-12-02: with SYS$OUTPUT a file, after the warning's
    traceback both of `POC_PUT_LINE`'s `LIB$PUT_OUTPUT`s, "before after"
    and a second line, returned `%X0001828A`, `RMS$_FLK`; with SYS$OUTPUT
    the procedure's `/OUTPUT=` log both lines came out. Fixed as decided:
    `POC_PUT_LINE` in `rtl/vax/PocRtl.mar` sets `POC_OUT_FAILED` when
    `LIB$PUT_OUTPUT` fails and writes the line by `POC_PUT_ERROR_LINE`,
    and once it is set writes every line there; `POC_LINES_EXIT`'s own
    fallback (bug 35, proposal 3) is gone, since `POC_PUT_LINE` now does
    it. The terminal's ways and `tools/vax-runtime-stub.mar` are
    unchanged. `vax-kept-line`'s case 4 writes a second line, "next", and
    its SYS$ERROR file now has a second version holding "before after"
    and "next" after the traceback's (approved by the user 2026-12-02);
    `doc/developer/vax-macro32-backend.md`'s `Out` paragraph says so.
    `make test-vax` passed (696), and the gate passed on atla, cymoril,
    artos and alerik.

41. **[fixed] The VAX backend refuses an `&` or `OR` value nested a few deep,
    which a condition takes.** Found 2026-12-02 (bug 39's `HoldsModule`,
    which `vax-poc` refused). As a condition of `IF`, `WHILE` or `REPEAT`,
    `&` and `OR` are jumps and hold no register. As a value (`RETURN`, an
    assignment, an argument), `ShortCircuit`
    (`src/back/vax/VaxCodeGenerator.Mod`) puts the left side's 0 or 1 in a
    register, pinned so it cannot be spilled, and keeps it there while the
    right side is evaluated: on the skipping path it is the result. Each
    enclosing `&`/`OR` holds one, and an element `buffer[i + 6]` pins two
    more (the pointer's address and the checked index), so R0-R5 run out
    and poc reports "an expression that needs more registers than R0-R5".
    `RETURN (i = j) & ((i + 6 = length) OR ~((CAP(buffer[i + 6]) >= "A") &
    (CAP(buffer[i + 6]) <= "Z") OR (buffer[i + 6] >= "0") & (buffer[i +
    6] <= "9") OR (buffer[i + 6] = "_") OR (buffer[i + 6] = "$")))`, with
    `buffer` a local `POINTER TO ARRAY OF CHAR`, is refused at the third
    `buffer[i + 6]`; without `(i = j) &` it is lowered. The left side's
    value is not needed once tested: where `a` decides, the result is a
    constant (FALSE for `&`, TRUE for `OR`). Proposed: a value `&`/`OR`
    uses the condition's jumps to two labels and only then makes its value
    in a register taken at the end (`MOVB #1` at the true label, `CLRB` at
    the false one), so no register is held across the right side; that
    also removes `ShortCircuit`'s own refusal "this & or OR (no register
    to join its two paths)". It changes the code of every `&`/`OR` value,
    so many fixtures' `expected-vax.mar`, object dumps and images, which
    the user reviews. Bug 39's `HoldsModule` was written as one test per
    statement to avoid it.

    Fixed 2026-12-02, decided with the user as a hybrid: when the right
    side is a leaf (`IsLeaf`: a constant, or a name with no selector),
    `ShortCircuit` keeps its code, the left side's register held across
    a right side that needs none and makes no call; otherwise the `&` or
    `OR` jumps as a condition does (`JumpOn`, to a false label) and takes
    its register only at the end, `MOVB #1` then `BRB` past `CLRB` at the
    false label, so no register is held across the right side and an `&`
    or `OR` nested in it holds none either. The refusal "this & or OR (no
    register to join its two paths)" is gone, with `OperandDesc.joining`,
    and `MoveOutOfR0R1` is `FreeR0R1`, which no longer spares a joining
    register. The code of fourteen fixtures' modules changes (seven
    fixtures' own, and rtl/vax's `Platform`, `GarbageCollectedHeap`,
    `RealDigits` and `Directories` in theirs), mostly shorter: a
    comparison branches straight on, a `BOOLEAN` variable is tested in
    place, and a call on the right side no longer moves a left side's
    register, so several entry masks lose R2; `vax-parameters`' `(x > 0) &
    (3 IN flags)` is six lines longer, `IN` having no jumping form. New
    fixture `vax-nested-and-or`: bug 39's expression and a mix of
    nested `&`, `OR`, `~` and calls in an assignment and arguments, run
    on both back ends (`test/vax-suite.list`). Every changed and new
    `expected-vax.mar` approved by the user 2026-12-02, its image made by
    `tools/vax-macro-image` on the guest. The `.MAR` line numbers in
    `vax-boolean-char`'s and `vax-calls`' debugger scripts and logs move
    with the code, each break still at its statement's first instruction
    or the `RET`, every value examined unchanged (approved by the user).
    `make test-vax` passed (700), and the gate passed on atla, cymoril,
    artos and alerik.

43. **[fixed] On VAX/VMS, `rtl/vax/GarbageCollectedHeap.Mod` made a
    program fails in the encoder.** Made a program (`poc -target
    vax-dec-vms -emit-vax-object GarbageCollectedHeap.Mod`, and
    `-emit-vax-image`) fails with three internal errors, "the VAX encoder
    found G^ of a symbol the module defines" for
    `GARBAGECOLLECTEDHEAP_INIT` (twice) and
    `GARBAGECOLLECTEDHEAP_S_EA118OLO` (its `SetStackBase`): the program's
    start calls the collector's initializer and `SetStackBase` through
    `G^` as another module's, and here they are the module's own.
    `-compile`, which makes no program, is unaffected. Found 2026-12-06 in
    item 21, comparing poc's outputs, and the same before item 21's
    changes. Nobody should make the collector a program, but poc should
    say so in words, or make the calls as the module's own.

    Fixed 2026-12-06 by making the calls as the module's own, as the user
    chose: when the main module is the collector itself
    (`collectorModule`), `GenerateModule`
    (`src/back/vax/VaxCodeGenerator.Mod`) declares neither symbol
    external, and the program's start calls the module's own initializer,
    which sets the collector up, then pushes FP and calls `SetStackBase`,
    both as the module's own, not by `G^`; the initializer is not called a
    second time. Every other program's start is unchanged. The fixture
    `vax-collector` now compiles `GarbageCollectedHeap` as a program, to
    MACRO-32 and an object at once, and its start goes to `result` (poc
    before the fix exits 1 there). On the guest the MACRO-32 assembled and
    both it and the object, linked with the installed `POCRTL.EXE`, ran to
    `%X00000001`.

44. **[fixed] `poc -strict -compile` and `poc -strict -library` accept an
    extension the checker finds.** Found 2026-12-06, looking into why a
    module named on the command line is parsed three times: `poc -strict
    -compile S.Mod`, with `VAR h: HUGEINT`, was silent on both back ends,
    where a program (`poc -strict S.Mod`, LLVM or VAX) reports "HUGEINT is
    not in the Oberon-2 report (-strict)". Only what the parser finds (a
    `VAR` section after a procedure) was reported, by `ReadMembers`'
    parse, the one made with `Diagnostics.strict` on; `RegenerateInterfaces`,
    `DiscoverModule` and `CheckVaxModule` checked a module named with it
    off, as for an import. `make check-strict` uses `-check`, so poc's own
    source was checked all along.

    Fixed 2026-12-06 with one of the three parses (`src/driver/Poc.Mod`),
    as the user chose: `RegenerateInterfaces` checks a module named on the
    command line with `-strict` as given, its imports still without, and
    keeps its tree and scope (`KeepChecked`, in its `LibraryMember`) for
    `DiscoverModule`, which neither parses nor checks it again. On LLVM
    every such module is kept, as `DiscoverModule` kept them already; on
    the VAX only the last one checked, so that at most one whole tree
    waits to be written (`doc/developer/vms-memory.md`, step 5), and
    `WriteVaxModules` drops it to its header once it is written; the
    others are checked again by `CheckVaxModule`, as before. The output
    for item 21's 1000-function program is unchanged on both back ends,
    and its VAX `-compile` on atla runs 11% fewer instructions (1.763 to
    1.570 billion). New fixture `poc-strict-compile`: `-compile` and
    `-library` with `-strict` on both back ends, an import's extension
    exempt and a parser's error reported once. `poc-verbose` now shows
    each module's source and its imports' `.sym` files read once, not
    twice.

45. **[fixed] `poc -opt 2 -compile` of a module body that calls many
    procedures became ten times slower with item 21's candidate I.**
    Since item 21's candidate I (13aa6620, internal linkage), `poc -opt
    2 -compile` of `tools/compile-speed`'s 400-function program takes
    19.0 s of CPU on atla, not 0.17.0's 1.9 s (found 2026-12-08, writing
    `doc/developer/performance-comparisons-after.md`; `-opt 0` is
    unchanged). poc's own part is unchanged; the time is clang's: with
    every procedure internal, LLVM inlines them all into the module
    body, which calls each with a constant, and `IndVarSimplifyPass`
    then takes 16 s of the 19 on that one function (`-ftime-report`).
    clang on the same program in C, its functions `static`, inlines
    them alike and takes 2 s, with `-fwrapv` too. Taking out the index
    checks, or the FOR loop's second exit, changes nothing; making the
    floor `DIV`/`MOD`'s two `select`s truncating brings it to 4.5 s, so
    the floor sequence (`sdiv`, `srem`, the sign test, two `select`s) is
    what IndVarSimplify finds costly in so large a function. It grows
    faster than the program: 0.28, 0.75, 2.83 and 19.6 s for 50, 100,
    200 and 400 functions. The program runs faster for I (5.55 to 4.65
    s), so the fix is more likely a floor `DIV`/`MOD` LLVM's SCEV
    handles better than undoing I; testing only the remainder's sign (as
    a positive constant divisor allows) was tried by editing the IR and
    did not help (18.9 s); a power of two as a shift or a mask is
    untried. Tried 2026-12-08 by editing main's IR of the compile
    program (clang `-O2`, CPU of three runs) and of the run program
    (REPS=50000, three runs each, interleaved, all printing 701074):
    as is 19.7 s, run 4.9 s; floor by the remainder's sign only 19.8 s,
    run 5.0 s; by a mask (`r + (r >> 31 & y)`, no `select`) 21.8 s, run
    4.9 s; truncating (wrong, a reference) 4.6 s, run 4.5 s; as is but
    `-mllvm -inline-threshold=-1000` 1.6 s, run 4.2 s; the module body
    marked `cold` 19.5 s, run 4.9 s. So no floor form avoids it, and
    I's gain is the internal linkage, not the inlining: run without
    inlining is the fastest of all. `perf` puts 74% of the 19.7 s in
    `ScalarEvolution::visitAndClearUsers` (SCEV forgetting values as
    IndVarSimplify rewrites, quadratic in one huge function). A fix
    would limit inlining into a module body (it runs once): e.g. calls
    from it marked `noinline` at the call site, or the body's
    statements kept out of line when it is large.

    Fixed 2026-12-08 (`src/back/llvm/LLVMCodeGenerator.Mod`), as the user
    chose: a direct call among the module body's statements outside any
    `WHILE`, `REPEAT`, `FOR` or `LOOP` is marked `noinline` at the call
    site. It runs once, when the module is initialized, so inlining it
    saves nothing, and a call in a loop is still inlined. The 400-function
    program now compiles in 2.4 s of CPU on atla (0.17.0 1.9 s, main
    19.7 s), and the run program still takes 5.0 s. The expected IR of
    six fixtures (`llvm-open-array-ir`, `llvm-procedures-ir`,
    `llvm-procedure-values-ir`, `llvm-reals-ir`, `llvm-system-ir`,
    `llvm-type-bound-ir`), reviewed by the user, gains `noinline` on such
    calls and nothing else.

46. **[fixed] `make vax-kit` fails in a checkout whose path has a `.`
    in it.** In a `mktemp -d` directory, for example: "make-vax-kit:
    -O2: 878 library files, 880 of them in a kit". Found 2026-12-08 by
    the benchmarks session, at e9be0761, in a fresh clone under
    `/usr/local/sw/tmp`. The check that every library file went into a
    kit (`tools/bootstrap/make-vax-kit`) counted `ls <base dir> <vms
    dir> | grep -c '\.'`, and with two directories `ls` prints a
    `<dir>:` header before each, which the `grep` counts too when the
    path has a dot.

    Fixed 2026-12-08: each directory is listed and counted alone
    (`ls <dir> | wc -l`, as the library directory itself is), and the
    two counts added. `make-vax-kit` with `VAX_KIT_DIR` under a
    `mktemp -d` directory with a `.` in its name now makes both kits.

47. **[fixed] `VT100.ResetBold` is SGR 21.** ECMA-48 makes SGR 21
    double underline (and many terminals take it so), not "bold off".
    Found 2026-12-08 building poc with voc 5.4.3, whose `VT100` now
    writes SGR 22 ("bold reset uses SGR 22" in its release notes), so
    `llvm-vt100`'s comparison with voc failed. poc's constant came from
    voc's. Fixed 2026-12-08: `ResetBold` is "22m" on both back ends, as
    `ResetDim`; SGR 22 turns off both bold and dim, as no single code
    turns off only one.

48. **[fixed] `SIZE` of a record with a field of an undeclared type
    stops poc with a floating point exception.** `TYPE R* = RECORD
    next: PEND; n: INTEGER END; CONST s* = SIZE(R);` reported the
    undeclared identifier, then died with SIGFPE on a plain `-check`.
    Found 2026-12-11 by `tools/parse-fuzz` on the `pocls` branch (item
    25 step 3), but no parse error is needed. The check goes on past a
    semantic error: the field's type is `Types.Undefined`, the stand-in
    `ResolveType` returns, and `SIZE(R)` was evaluated anyway.
    `MemoryLayout.BasicSize` gives `Undefined` size 0, so its alignment
    was 0 too, and `RecordSize`'s `RoundUp` divided by it. An array of
    an undeclared type, as a field, did the same.

    Fixed 2026-12-11: `MemoryLayout.Align` is at least 1, and
    `ConstantEvaluator.SizeBound` gives `SIZE` of a type that holds
    `Undefined` (in a field, an element or a base type, not behind a
    pointer) the undefined value, so nothing after it reports again: an
    `ARRAY s OF CHAR` gets no message. Fixture
    `semantic-reject-size-of-undefined`.

49. **[fixed] A record that holds an extension of itself with no
    pointer between is accepted, and a constant of it overflows poc's
    stack.** `Point = RECORD x: INTEGER; p: RECORD (Point) z: INTEGER :=
    7 END END` was "semantic OK", although `Point` contains itself, and
    `CONST origin = Point{x := 0};` then overflowed the stack (SIGSEGV).
    Found 2026-12-11 by `tools/parse-fuzz` on the `pocls` branch (item 25
    step 3), where parser recovery made such a type out of a missing
    `END`; main did it with no parse error. `ResolveQualidentType`
    refuses a record still being resolved, named directly ("a record may
    not directly contain itself"), but not as a record's base type,
    since an extension of it is legitimately reached through pointers
    (voc's Lola `LSB.Mod`, fixture `llvm-extension-through-pointers`),
    and it did not ask whether a pointer was between.

    Fixed 2026-12-11: the checker keeps the named records whose fields
    are being resolved, each with the number of pointer bases being
    resolved when it began, and refuses such a record as a base where
    no pointer base began since ("a record may not directly contain an
    extension of itself; use POINTER TO instead"): in a field, an array's
    element, a nested record, and a procedure type's parameter, as a
    record naming itself there already was. Through a pointer, anonymous
    or a forward `POINTER TO`, it is accepted as before. Fixture
    `semantic-reject-direct-self-extension`.

50. **[fixed] A real constant with an empty scale factor is accepted.**
    Found 2026-12-14 writing the Reference Guide's syntax appendix (item
    26 of "Ongoing implementation enhancements"). `x := 1.0E; y := 2.D;`
    checked with no error, where `Oberon2.pdf` section 3 requires
    `ScaleFactor = ("E" | "D") ["+" | "-"] digit {digit}`:
    `Lexer.ScanRealTail` read the exponent's digits with a `WHILE` that
    accepted none.

    Fixed 2026-12-15: `ScanRealTail` reports "digit expected in scale
    factor" at the character where the digit should be, after the `E`
    or `D` and any sign, and still returns the real token, so parsing
    goes on. Fixture `lexer-empty-scale-factor`.

51. **[fixed] `llvm-coroutines-traps` (case 6) and `llvm-tasks-traps`
    (case 13) fail at `-opt 2` on 32-bit x86.** Found 2026-12-15
    running `check-opt2` on cymoril for item 27 of "Ongoing
    implementation enhancements". Each makes an object whose finalizer
    transfers (or yields) in `DropFinalizedObject`, so that no copy of
    its pointer is left in the module body's frame, then calls
    `GarbageCollectedHeap.Collect` and expects the finalizer to run
    there (trap 17). Optimized on i386 the object survived: the body
    printed "not reached", and the finalizer ran only at exit, where it
    trapped before `kept`'s "finalized 1".

    The cause, found by searching the stack for the pointer from
    `Coroutines.ScanStacks` (it was nowhere else, and on the idle
    coroutine's stack not at all): a dead slot of
    `DropFinalizedObject`'s frame (its argument to `RegisterFinalizer`),
    below the body's frame, at the depth where `Collect`'s frame lies,
    which `Collect` never writes and `MarkFromStack` scans. Neither
    inlining nor the runtime: the conservative scan seeing stale stack,
    which a fixture cannot rule out by where it makes the object alone.
    Overwriting the stack below the body first with a large local array
    fixed the coroutines case but not the tasks one, since the wiping
    procedure's own frame header (saved registers, alignment) covers
    other slots than the dropping procedure's.

    Fixed 2026-12-15 in the fixtures alone: `DropFinalizedObject` takes
    the finalizer, and the body calls it twice, first with the one that
    traps and then with `FinalizeQuietly`, which does nothing. The same
    code at the same depth writes the second object's pointer over every
    slot that held the first's, so the first is unreachable at any
    optimization level, and the second, kept or not, prints nothing.
    Both fixtures pass on cymoril at `-opt 2` and `-opt 0`, and on atla.

54. `tools/vax-do` stops with "invalid or incomplete multibyte or wide
    character" when what the procedure writes to the terminal, past
    `/OUTPUT`, has a byte that is not UTF-8 [fixed] (found 2026-12-24 by
    item 34's probe): expect, here on Tcl 9.0.2, decodes the telnet
    session in the host's locale, and MMK's copyright line has a Latin-1
    copyright sign. The procedure's log was then not brought back.

    Fixed 2026-12-25: `vax_login` (`tools/vax-login.tcl`), which
    `vax-do`, `vax-run` and `vax-assemble` share, has the session read as
    iso8859-1 whatever the locale. No fixture: checked by hand with a
    procedure that writes the byte A9 (hexadecimal) to `SYS$COMMAND`,
    which failed before and brings its log back now, and with seven of
    the guest's fixtures, through all three tools.

55. For `vax-dec-vms`, `-o` in a directory that does not exist stops poc
    with the runtime's "file not created: .../bin/Sums.com" (or, built
    by voc, "no such directory") and status 99, not a message of poc's
    and status 1 [fixed] (found 2026-12-25 while writing item 34's
    guide; in 0.23.0 too): `Files.Register` in
    `VaxToolchainDriver.WriteBuildProcedure` ends the program. For LLVM
    the linker says so and poc fails with 1. `-output-dir` makes its
    directory; `-o` does not, for either back end, and is an error (the
    user, 2026-12-25). Fixed 2026-12-25:
    `Poc.VaxImageDirectoryExists`, asked before any module is compiled:
    "poc: cannot write bin/Sums: there is no directory bin/", status 1.
    Fixtures `vax-o-directory` and, on the guest, `vax-poc`.

## Ongoing library enhancements

3.  OutStr should have versions of the appropriate procedures that
    take a parameter `VAR pos: LONGINT` so the routines don't have to
    keep iterating over the earlier elements of the strings.  Those
    procedures would first check that `pos` points to the null
    character that ends the string. If it does, it inserts there.  If
    it doesn't, it moves forward to where that string ends and then
    inserts.  When the procedures return, `pos` points to the position
    of the new end-of-string null character. [done]
    - Done (2026-11-18): each `OutStr` procedure has a twin, its name
      with `At` added (`CharAt`, `StringAt`, `LnAt`, `IntAt`, `HexAt`,
      `CardAt`, `CardHexAt`, `RealAt`, `LongRealAt`), whose last
      parameter is `VAR pos: LONGINT`, as above. A `pos` outside the
      string, or with no 0X after it, starts the search from the
      string's beginning, as the others do (the user, 2026-11-18); a 0X
      at `pos` is taken for the end without a look before it. The
      others now call their twins. Fixtures `llvm-outstr` and
      `vax-outstr` (in `rtl/vax` too, a copy kept the same).

4.  An Oakwood `Coroutines` module on both back ends [done] (the user,
    2026-11-13; Phase 19's candidate 7, option B of
    `doc/research/concurrency-survey.md`, whose section 8 probed it):
    `Init` and `Transfer`, plus `Free` and `DefaultStackSize`, a hook for
    suspended stacks in each `GarbageCollectedHeap`, a context switch in
    C for x86-64, i386 and arm64 and in MACRO-32 for the VAX, and trap
    statuses 16-18. No compiler change. The plan, eight decisions
    (accepted by the user 2026-11-13) and six phases, the first of them
    probes (pofltk, debuggers, the VAX's quota), is in
    `doc/developer/coroutines.md`. Implemented 2026-11-13 in `rtl/llvm`
    and `rtl/vax` (fixtures `llvm-coroutines-*`, `vax-coroutines-*`),
    with the User's Guide's chapter 11 and the VAX/VMS Guide's
    "Coroutines".

5.  A `Tasks` module on both back ends [done] (the user, 2026-11-14; Phase
    19's candidate 7, option C of `doc/research/concurrency-survey.md`,
    whose section 10 records its probes): cooperative tasks over
    `Coroutines`, the same Oberon source in `rtl/llvm` and `rtl/vax`,
    with Mesa conditions, mutexes, channels, `Select`, `Sleep`, `After`,
    events a signal handler or an AST may post, a replaceable idle step
    (for pofltk), `AwaitReadable`/`AwaitWritable` on POSIX, a
    `TaskInput` module, and trap statuses 19 and 20. No compiler
    change. The plan, fourteen decisions (decided 2026-11-14, Phase 8)
    and seven phases (7-13), is in `doc/developer/tasks.md`; the work
    is on the `tasks` branch. Implemented 2026-11-14 in `rtl/llvm` and
    `rtl/vax` (fixtures `llvm-tasks-*`, `vax-tasks-*`), with the User's
    Guide's chapter 12 and its examples, and the VAX/VMS Guide's
    "Tasks".

6.  Timed descriptor waits in `Tasks` [done] (the user, 2026-11-15, for
    posockets' deadlines and a server's stop, `~/Repos/Oberon/posockets/
    PLAN.md`): `AwaitReadableFor(fd, ms)` and `AwaitWritableFor(fd, ms)`
    return whether `fd` became ready before `ms` passed.
    `doc/developer/tasks.md`, decision 15; fixtures `llvm-tasks-timed`
    and `llvm-tasks-traps`' cases 17 and 18.

7.  System services beyond voc's `Platform` [done] (the user, 2026-11-16,
    after pogemini's rc scripts). A plan: its decisions were accepted by the
    user on 2026-11-16, and revised the same day once poDateTime was
    found to have the clocks. The names were chosen by the user on
    2026-11-16: `StopRequests` for the module and **pounix** for the
    Unix library. All four steps are done (2026-11-16).

    **Why.** The programs built on poc so far each carry C for the same
    operating-system services, because poc can't name `struct stat`,
    `struct sigaction`, `struct passwd`, the `O_*` and `S_IS*` macros
    or `errno` portably across Linux, the BSDs, i386 and amd64:

    | Where | What its C does |
    |---|---|
    | pogemini `GemServer.c` | catches SIGTERM and SIGINT once each, and makes a UTC timestamp by hand |
    | pogemini `GemUser.c` | becomes another user: `getpwnam`, `initgroups`, `setgid`, `setuid` |
    | pogemini `GemFiles.c` | `realpath`, `open` with `O_NOFOLLOW`/`O_NONBLOCK`/`O_CLOEXEC`, a file's kind by `fstat` |
    | polibtls `Tls.c` | a monotonic clock in ms; whether a descriptor is non-blocking |
    | posockets `Sockets.c` | sockets, plus another monotonic clock and ignoring SIGPIPE |
    | polibtls `test/TestPeers.c`, copied as pogemini `test/Child.c` | runs a child process without a shell, waits for it, kills it |

    So some of it is already written twice: the monotonic clock, and
    the child-process helper. The lessons are scattered too: the
    timestamp is made by hand because the first `gmtime_r` loads the
    UTC zone with `tzload`, which needs more than 64 KiB of stack on
    NetBSD and 32 KiB on OpenBSD, more than a task's stack, and
    overran it.

    **Decisions** (accepted by the user 2026-11-16):

    1. **`Platform` keeps voc's interface**, and gets no extension
       module (`PlatformEx`). This is the same reasoning as
       Directories (7e25bbb):
       - its stated purpose is that a program written against voc's
         `Platform` compiles unchanged;
       - Stage 0 is built by voc against voc's own `Platform`;
       - every module in `rtl/` has an implementation in `rtl/llvm`
         and `rtl/vax`.

       A single extension module would also mix services VMS can give
       with ones it can't.
    2. **Portable services become small `rtl` modules, one per concern**,
       each with the same interface in `rtl/llvm` and `rtl/vax`, as
       `Directories` is, **unless a library already gives them**. poc's
       own source doesn't need them, so they need no `rtl/voc` version
       unless that changes. Of the candidates, only stop requests are
       left for `rtl`.
    3. **Services that only make sense on Unix go in a library outside
       poc**, a sibling of posockets, made when a second program needs
       them. It is to be called pounix (the user, 2026-11-16).

    **Clocks: poDateTime, not `rtl`** (revised 2026-11-16). A clock
    module was first proposed for `rtl`. poDateTime
    (`~/Repos/Oberon/poDateTime`, all six steps done, on Linux, the
    BSDs and VAX/VMS 5.5-2) already has one: `Clocks.Monotonic`,
    `Clocks.Now` as an `Instant`, and `TimeStrings`' ISO 8601 and RFC
    3339 forms. So polibtls, posockets and pogemini take poDateTime
    as a dependency instead, in place of their own monotonic clocks
    and pogemini's hand-made timestamp. Its design
    (`doc/date-time-design.md`) settled the VAX's side, which the user
    confirmed from the production VAX they maintain:
    - **VAX/VMS 5.5-2 has no UTC** (Q7, Q22). The system clock is local
      time, set with `$SETIME` at the changes of daylight saving time
      (on the user's VAX, every night from a NIST time server); there
      is no `SYS$TIMEZONE_DIFFERENTIAL`. `Clocks.Now` turns local time
      into UTC through the `TZ` logical's POSIX rule, or, without one,
      `Fixed(0)`, when `Now` is really local time.
    - **The monotonic clock is `EXE$GL_ABSTIM_TICS`** (Q8), 10 ms ticks
      since boot, read through `SYS.STB` by an unprivileged program,
      with its wraps every 497 days counted. Setting the clock doesn't
      move it.

    `rtl/vax/TaskWaiting.Now` still reads `$GETTIM`, so Tasks' deadlines
    on VMS move when the clock is set; that is "Ongoing bug fixing" 22,
    since Tasks can't import a library.

    **To check before the programs move to poDateTime:** that
    `Clocks.Now` and `TimeStrings`' ISO 8601 formatting run in a 16 KiB
    task on NetBSD and OpenBSD. On Unix `Clocks.Now` takes the UTC path
    (`clock_gettime`, no `localtime`); `TimeStrings`' stack use is not
    yet measured. [done 2026-11-16: a probe used up a 16 KiB task's
    stack in 256-byte frames until it hit the guard page, with and
    without `Clocks.Now` and `TimeStrings.Instant`; they cost 3 frames
    on NetBSD and OpenBSD, amd64 and i386, and 6 on FreeBSD and Linux,
    so at most about 2 KiB.]

    **Candidate for `rtl` (decision 2): stop requests**, now
    `StopRequests` (done; below). It would catch the requests to stop and let the program
    ask which came, 0 if none:
    - on Unix, SIGTERM and SIGINT;
    - on VMS, perhaps Ctrl-C or Ctrl-Y through an AST.

    Each is caught only once, so that a second request ends the
    program at once (pogemini's `SA_RESETHAND`).
    - **Waking a task:** an option to post a `Tasks.Event` on a
      request, so that a server waiting in `Tasks` learns of it at
      once. Done through a procedure the program installs, so that the
      module doesn't import `Tasks`.
    - **Rules:** it follows the rules of "Threads and signal handlers"
      (c67aad2) for what a handler may do.
    - **Platform's interface stays:** `Platform.SetInterruptHandler`
      (voc's, SIGINT only) is unchanged.
    - **Users:** pogemini's `GemServer.catch` and `caught`.
    - **VMS:** what VMS offers to match SIGTERM is to be found out.

    **Candidates for the Unix library (decision 3):**
    - becoming another user, all-or-nothing, with a check that root
      can't be regained;
    - running a child process with its arguments as a list, with no
      shell and so no quoting, then waiting for it and killing it.
      pogemini runs `openssl` through `Platform.System`, so through the
      shell;
    - `realpath`, opening with flags, a file's kind, whether a
      descriptor is non-blocking.

    **pounix's first contents: what pogemini's C becomes** (with the
    user, 2026-11-16). The aim is that pogemini keeps no C of its own,
    and that the next program takes these services from pounix rather
    than from a copy of pogemini's C. The services go to pounix; what
    is pogemini's policy stays in pogemini, rewritten in Oberon on
    pounix:
    - **To pounix:**
      - users, all of `GemUser.c`: whether the process runs as root,
        and becoming another user for good (`getpwnam`, then
        `initgroups`, `setgid`, `setuid`, then a check that root can't
        be regained); perhaps also looking up a user's IDs and home on
        its own;
      - `realpath` (`gemfiles_resolve`);
      - files by descriptor, the general part of `GemFiles.c`: opening
        with flags (`O_RDONLY`, `O_NONBLOCK`, `O_NOFOLLOW`,
        `O_CLOEXEC`), a file's kind by `fstat` (regular, directory,
        other), reading into a buffer with `EINTR` retried, closing,
        and a failure's cause as a few kinds from `errno` (no such
        file, not permitted, other);
      - child processes: running a command from a list of arguments,
        with no shell, then waiting for it or killing it, for
        `GemCert`'s `openssl`, which now goes through the shell by
        `Platform.System`. This already has more than one user: the C
        helpers polibtls's `test/TestPeers.c` (`Spawn`, `Wait`,
        `ReadLine`, `Kill`) and pogemini's `test/Child.c`.
    - **Stays in pogemini, in Oberon:** a file must lie under the
      capsule's root once resolved; a hidden name (beginning with ".")
      is never served; which failures count as "not found" for Gemini
      (`EACCES` among them); and the order `GemFiles` relies on:
      resolve, check, then open with `O_NOFOLLOW` in case the last name
      became a link in between.
    - **Not pounix:** `GemAccess`'s `Platform.GetTimeOfDay` moves to
      poDateTime's `Clocks`, missed in step 3; `Platform.getEnv` and
      `Platform.IdentifyByName` are poc's and stay. polibtls's check
      that a descriptor is non-blocking (`Tls.c`) probably stays too,
      rather than make a library depend on pounix for one call.

    Child processes have a second user already, so the trigger in
    decision 3 and step 4, "when a second program needs them", is
    arguably met; the user decided to start pounix at once
    (2026-11-16), as `~/Repos/Oberon/pounix`, with the modules
    `UnixErrors`, `UnixUsers`, `UnixFiles` and `UnixProcesses`.

    Ignoring SIGPIPE stays in posockets, where it matters.

    **To check first:** `Platform.GetClock` calls `localtime`
    (`Platform.c`). Its first call in a task probably overruns a small
    task stack on NetBSD and OpenBSD, as `gmtime_r` did in pogemini.
    If it does, the fix belongs in "Ongoing bug fixing", whatever
    becomes of this plan. Checked 2026-11-16: it does, on NetBSD amd64
    and OpenBSD i386; that is "Ongoing bug fixing" 24, fixed.

    **Steps:**
    1. Choose the names with the user: the stop-request module and the
       Unix library. [done: `StopRequests` and pounix, 2026-11-16]
    2. The stop-request module in `rtl/llvm` and `rtl/vax`, with:
       - fixtures, including one that runs it in a 16 KiB task on the
         BSD hosts;
       - its `rtl/llvm/README.md` entry;
       - the Reference Guide regenerated.

       [done 2026-11-16] `StopRequests`: `none`, `interrupt`,
       `terminate`, `Catch`, `Latest` and `SetNotifier(Notifier)`, a
       `PROCEDURE` called from the handler, which may post a
       `Tasks.Event`.
       - **On Unix** (`StopRequests.c`), `Catch` installs a handler for
         SIGINT and SIGTERM with `SA_RESTART | SA_RESETHAND`, each
         blocking both, and counts the notifier in `Platform.c`'s
         `handlers-running`, so a `Transfer` in it traps as in
         `Platform`'s handlers. It replaces a SIGINT handler
         `Platform.SetInterruptHandler` set, and the reverse.
       - **On VMS** it is `Platform.SetInterruptHandler` with its own
         handler, which takes itself away, so the next CTRL/C acts as
         CTRL/Y. `terminate` is never reported there: what matches
         SIGTERM on VMS is still to be found out.
       - **Fixtures:** `llvm-stop-requests` raises SIGINT from a 16 KiB
         task, waking another awaiting the posted event, then SIGTERM,
         SIGINT after `Catch` again, and the SIGINT after that, which
         ends the program (status 130); under `-O2` and `-OC`.
         `vax-stop-requests` runs on the guest over telnet, so with the
         AST armed on a terminal. Nothing there types CTRL/C, so it
         checks only that `Latest` stays `none` and the program ends
         normally. A caught CTRL/C on VMS is not yet tested.
    3. polibtls, posockets and pogemini move to poDateTime's clocks
       (after the 16 KiB check above) and to the stop-request module
       in their next release. This raises the poc they need to the
       release that has the module, so do it when they need a new poc
       anyway.

       [done 2026-11-16, with poc 0.14.0 and poDateTime 5ae9a47] Each
       now needs poDateTime, installed by the same poc, and stops
       `make` with a message (pogemini's `make deps`) without it.
       - **polibtls** (cfb12e0): connections' deadlines take
         `Clocks.Monotonic`, in place of its own `CLOCK_MONOTONIC`; its
         example GeminiHello stops on SIGINT or SIGTERM through
         `StopRequests`, finishing its connections, which `TestGemini`
         checks with a request in progress.
       - **posockets** (08b6e48): `Sockets.Now`, and so the deadlines,
         take `Clocks.Monotonic`; its least poc stays 0.13.0.
       - **pogemini** (bc1aa0d): `GemServer.c` is gone. `Listen` calls
         `StopRequests.Catch`, and the log's time is `Clocks.Now` and
         `TimeStrings.Instant`, in the same format.
       Each passed its tests on Linux (polibtls and posockets under
       valgrind as well) and on all five BSD hosts.
    4. The Unix library, as a project of its own, when the next program
       needs one of its services.

       [done 2026-11-16, with poc 0.14.0] pounix
       (`~/Repos/Oberon/pounix`, its PLAN.md), with the modules
       `UnixErrors`, `UnixUsers` (`Root`, `Become`), `UnixFiles`
       (`Resolve`, `OpenRead`, `KindOf`, `Read`, `Write`, `Close`) and
       `UnixProcesses` (a command as a list of arguments, with no
       shell; `Start`, `Wait`, `Signal`, pipes):
       - **pounix** (c6070a7): Phases 1 to 6. Each module is tested on
         Linux and checked under valgrind. `gmake test` and the
         root-only test pass on all five BSD hosts. `make install` was
         checked by building README's example from an installed copy.
         Two differences between systems were found, both in the tests:
         - A FIFO no writer has yet opened reads as `EAGAIN` on
           FreeBSD, and as the end of the file on the other systems.
         - FreeBSD and OpenBSD have no `/proc/self/fd`, so the
           close-on-exec checks now ask a child shell to redirect from
           the descriptor instead.
       - **pogemini** (dbf5250) keeps no C of its own:
         - `GemUser` gives way to `UnixUsers`, and `GemFiles.c` to
           `UnixFiles`. The rules for serving files are unchanged, now
           in Oberon: under the root once resolved, no hidden name, the
           same failures counted as "not found", and the file opened
           without following a final link. The root and hidden-name
           checks were each tested by taking them out, which made
           TestFiles fail.
         - `GemCert` runs `/bin/sh` through `UnixProcesses`, with a
           fixed script and its values as `$1` to `$3`, in place of a
           quoted command line through `Platform.System`. So a
           certificate directory may now have `'` in its name.
         - `GemAccess`'s `Platform.GetTimeOfDay` became `Clocks.Now`
           and `Instants.UnixSeconds`, as planned above (not pounix).

         pogemini passed `make test` on Linux (299 checks) and on all
         five BSD hosts.

       Not moved, and why:
       - The test helpers that start child processes, polibtls's
         `test/TestPeers.c` and pogemini's `test/Child.c`, could use
         `UnixProcesses`. But `TestPeers.ReadLine` and pogemini's tests
         need a wait with a time limit, which pounix doesn't offer: it
         is one of pounix's open questions, until a user asks.
       - polibtls's `Tls.c` (whether a descriptor is non-blocking)
         stays, as expected above, so polibtls doesn't depend on pounix for one
         call.

8.  `In.Peek` (the user, 2026-11-19, for pounicode's
    `Utf8Files.InRune`, `~/Repos/Oberon/pounicode`): the next byte of
    standard input, without consuming it. [done]
    - Done (2026-11-19): as proposed, in `rtl/llvm/In.Mod` and
      `rtl/vax/In.Mod`, named in both head comments and in
      `rtl/llvm/README.md`. Fixtures `llvm-in-peek` (each case below,
      the 0X byte included, and `Peek` before `Int`) and
      `vax-in-peek` (the same program, a `y` for the 0X byte, which a
      VMS text record sent by FTP cannot be counted on to keep).

        PROCEDURE Peek*(VAR ch: CHAR);
        BEGIN
          IF input.Ready() THEN ch := nextch; Done := TRUE
          ELSE ch := 0X; Done := FALSE
          END
        END Peek;

    - Why: a UTF-8 decoder must read the byte after a lead byte to
      learn whether the sequence goes on. Given `E2 'x'`, `InRune`
      should return U+FFFD and leave the `x` for the next read, as
      Go's `bufio.Reader.ReadRune` and pounicode's `ReadRune` on a
      `Files` rider (which `Set`s back) do. `In.Char` is the only way
      to read a byte, so the `x` is consumed. Without `Peek`,
      `Utf8Files` must keep a one-byte pushback of its own, which is
      lost to a program that calls `In.Char` or `In.Line` after an
      invalid sequence.
    - Cost: `In` already reads one byte ahead (`nextch`, `readstate`),
      and its private `StandardInput.Ready` and `Current` already do
      the work. `Peek` is a call and a test of `readstate`: no new
      buffering, no extra `getchar`, and no change to the other
      procedures.
    - Blocking: at the start or after a line end (`readstate =
      pending`), `Peek` must call `getchar`, so on a terminal it waits
      for the next line, as any reader would to answer the question.
      `InRune` only peeks after a lead byte, where `Advance` has
      already read the next byte, so correct input never blocks
      earlier than with `In.Char` alone.
    - End of input: `Done` is FALSE and `ch` is 0X, as with `In.Char`,
      so a real 0X byte (`Done` TRUE) is told apart from the end.
    - Both back ends: `rtl/vax/In.Mod` has the same `nextch` and
      `readstate` lookahead, so the procedure is the same there.
    - Not in Oakwood or voc's `In`: it is an addition, like `Card` and
      `HugeCard`, and goes in the module's head comment and
      `rtl/llvm/README.md`.
    - Fixture: `Peek` then `Char` on the same byte; `Peek` twice; `Peek`
      at the end (Done FALSE); a 0X byte (Done TRUE); a line end, then
      `Line`.

10. **[done] `Out.Hex` as voc 5.4.3's, and `HexDigits`.** Found 2026-12-08
    building poc with voc 5.4.3, whose `Out.Hex(i: LONGINT)` now writes a
    blank and then the low 32 bits of `i` as 8 digits, as ETH Oberon's
    `Out.Hex` does, and whose new `HexDigits(x, n: HUGEINT)` writes as
    many digits as `x` needs, at least `n` (8 for `n <= 0`), and 16 for a
    negative `x`. poc's `Hex(x, n)` was voc 2.1.0's two-argument one.
    Following voc (the user, 2026-12-08): `Out`, `Err` and `OutStr` (with
    `HexAt` and `HexDigitsAt`) on both back ends get the two, poc's own
    source and fixtures, the guides' examples and the user's projects (but
    vishap-bugs, whose reproducers are for voc 2.1.0) call `HexDigits(x,
    n)` for the old `Hex(x, n)` (`HexDigits(x, 1)` for `n = 0`), or
    `Hex(i)` where a 32-bit value that may be negative was shown in 8
    digits.

## Ongoing language enhancements

4. **External variables** [done] (decided 2026-10-28, `000-todo.org`): `VAR
   ["C", "environ"] environment-: SYSTEM.ADDRESS;` names storage another
   language defines, read and written in place, in place of an external
   procedure's address and `SYSTEM.GET`/`PUT`. Proposals E1-E8 in
   `doc/developer/language-extensions.md`, "External variables",
   approved by the user 2026-10-28 with the attribute on each
   declaration, and implemented for both backends (fixtures
   `llvm-external-variable`, `semantic-reject-external-variable`,
   `vax-external-variable`).

5. **Predeclared unsigned types** [done] (decided 2026-11-01, `000-todo.org`):
   `SHORTCARD`, `CARDINAL`, `LONGCARD` and `HUGECARD`, as wide in each size
   model as `SHORTINT`, `INTEGER`, `LONGINT` and `HUGEINT`, a family apart
   with the rules of `SYSTEM.CARDn`, which stay. A program with no `SYSTEM`
   import also needs a way across the families and a way to read one, so
   the plan adds a predeclared `VAL(T, x)` and `In.HugeCard`, accepted by the
   user 2026-11-01. The plan, its six steps and what they change are in
   `doc/developer/predeclared-unsigned-types.md`. Done 2026-11-01, on both
   backends (fixtures `semantic-predeclared-cardinal`,
   `semantic-strict-predeclared-cardinal`, `semantic-reject-predeclared-val`,
   `llvm-predeclared-cardinal`, `llvm-predeclared-cardinal-import`,
   `llvm-predeclared-val`, `vax-predeclared-cardinal`,
   `vax-predeclared-val`).

6. **Indexing a string constant** [done] (found in polibtls, 2026-11-15, poc
   0.13.0; recorded 2026-11-19): with `CONST certs = "..."`, poc refuses
   `certs[i]` ("'[' requires an array or a pointer to an array") and
   `LEN(certs)`, and polibtls passes the constant as a value `ARRAY OF
   CHAR` parameter to index it. `Oberon2.pdf` does not allow it (§8.1
   indexes only an array; a string constant is not one), nor does voc
   (err 79, err 131). Proposals S1-S8 in
   `doc/developer/language-extensions.md`, "Indexing a string constant":
   the constant read as a read-only `ARRAY m+1 OF CHAR`, `s[k]` folded,
   `s[i]` index-checked, `LEN(s)` the constant `m+1`, `-strict` rejecting
   both; approved by the user and implemented 2026-11-19, on both back
   ends (fixtures `llvm-string-constant-index`,
   `semantic-reject-string-constant-index`,
   `semantic-strict-string-constant-index`, `vax-string-constant-index`).

## Ongoing implementation enhancements

8.  poc on VAX/VMS needs less memory and a smaller working set [done]
    (the user, 2026-10-22; left open by Phase 16): what holds poc's
    memory, and the plan to reduce it in seven steps, measuring first,
    are in `doc/developer/vms-memory.md`. Each step was made, or tried
    and dropped (step 3, and step 7's items 2-4), by 2026-10-23; the
    results are in `doc/developer/vms-memory-results.md`, and the work
    was released in 0.9.0 (2026-10-24).

9.  Linking what poc did not compile [done] (the user, 2026-10-27;
    `000-todo.org`): a program or library can be linked with objects and
    libraries of other languages on every target. Every part below was
    released in 0.10.0 (2026-10-28).
    - `-link <line>` for vax-dec-vms [done]: each argument a line of the
      Linker's options file, in programs' and libraries' links, and
      recorded in a library's manifest as on LLVM
      (`doc/developer/vax-macro32-backend.md`, section 13). Fixture
      `vax-link`, run on the guest.
    - `-target vax-dec-vms` on Unix refuses the options only the LLVM
      back end has, as poc on VMS does, rather than ignoring them (the
      user, 2026-10-27) [done]. Fixture `poc-vax-target-llvm-options`.
    - Object files named on the command line, `.o` on Unix and `.obj` on
      VMS, linked into the program or put in the library [done]: designed
      (2026-10-27) in seven proposals, 1-4 and 7 in
      `doc/developer/llvm-toolchain.md`, "Object files on the command
      line", 5 and 6, the VAX's, in `doc/developer/vax-macro32-backend.md`,
      section 13.1. The guest showed (2026-10-27) that a VMS object
      fetched by FTP in binary loses its record boundaries, so on Unix
      poc takes only a counted-form object and refuses others; and a
      VAX library reads an object's global symbols to make them
      universal (the user, 2026-10-27). LLVM first, then the VAX. The
      LLVM side, 1-4 and 7, is done (2026-10-27; fixture
      `poc-object-files`); the VAX's 5, `-build`, too (2026-10-27;
      fixture `vax-build-object-files`); and 6, `-library`, too
      (2026-10-27; fixture `vax-library-object-files`, run on the guest),
      the entry points read from the object's GSD records by
      `ObjectRecords.Open` and `Get`, VMS's over `RecordFiles`' below.
    - A program on VMS that writes an object in the counted form, the
      reverse of OBJCONVERT (the user, 2026-10-27) [done]: `OBJCONVERT
      -COUNTED <object> <counted file>` reads the object's records and
      writes each as its count, its bytes and a pad byte after an odd
      count, into a file of fixed 512-byte records, so that FTP in
      binary brings to Unix what poc's `-build` takes there; the zeros
      after the last record end a counted file. Six proposals, approved
      and done 2026-10-27 (`doc/developer/vax-macro32-backend.md`,
      section 13.2), with `RecordFiles.Open`, `Get` and `CreateFixed`.
      Fixtures `vax-objconvert-counted`, run on the guest, and
      `vax-build-object-files`.
    - Options files named on the command line for vax-dec-vms, `.opt`
      among `-build`'s or `-library`'s files (proposal 9, approved by
      the user 2026-10-28, "recorded like -link") [done]: poc reads each
      and adds its lines after the `-link` arguments, as `-link`'s, so a
      library's manifest records them and every program linked with the
      library gets them; blank and comment lines left out, a line ending
      in `-` joined with the next (`doc/developer/vax-macro32-backend.md`,
      section 13.3). The guest showed first (2026-10-28) that a recorded
      `PSECT_ATTR` line is harmless in a program that does not need it.
      Fixture `vax-options-files`, run on the guest.

10. Libraries without a shared object [done] (the user, 2026-10-31; found
    by pofltk, whose `make install` fails where FLTK is static libraries
    built without `-fPIC`): `poc -library` always linked a shared object,
    and that step failed before the manifest was written. What that
    implies, the `-no-shared-library` option, built in nine steps, and
    how pofltk detects when to pass it are in
    `doc/developer/static-only-libraries.md`. poc's part, steps 1-7, is
    done with fixture `llvm-library-no-shared`, the release, step 8, was
    0.11.0, and pofltk's part, step 9, is pofltk's `c1e03a8`.

11. A VMS site rebuilds poc through the object back end [done] (the user,
    2026-11-06, while installing 0.11.1 in `DUA1:[POC]`): after `@BUILD`
    has made `POC.EXE` from the kit's MACRO-32, a new procedure in the
    base kit, `BUILDVIAOBJ.COM`, has that poc compile its own source in
    `[.SRC]` and link a new `POC.EXE` from the objects it writes, with
    only the runtime's `[.SRC.RTL]POCRTL.MAR` assembled by `MACRO`. The
    kit already carries every source file this needs, so the procedure
    is the only new file. Today a site can do it only by hand, as the
    VAX/VMS Guide's "Building poc from its source on VMS" says; `make
    vax-stages` reaches the objects' fixed point on the guest, but from
    a V1 cross-compiled on Unix, not from a kit's poc; and `make
    check-vax-kit CHECK_VAX_KIT_FLAGS=-full` compiles `[.SRC]` with the
    kit's poc, but under `-vax-macro32`. Nothing yet builds poc from a
    kit's poc through objects. What was proposed to the user, 2026-11-06,
    each point still to be settled with them:
    - **It runs only after `@BUILD`:** it refuses unless `[.BIN]POC.EXE`
      exists and `POC -VERSION` names the kit's version (`VERSION.TXT`).
    - **It writes the arguments itself:** `FULL.ARGS` as the guide has
      it (`-OC`, since poc needs a 64-bit `LONGINT`;
      `-clear-library-path`, from source alone; the seven `-import-path`
      directories; `-build [-.SRC.DRIVER]POC.MOD`), in a directory of its
      own, such as `[.OBJBUILD]`, then `POC @FULL.ARGS` and `@POC`.
    - **It leaves the installed poc alone** unless asked: the new
      `POC.EXE` stays in its own directory, and only a parameter such as
      `INSTALL` copies it to `[.BIN]`, keeping the old one, and only
      after the check below has passed, so that a failure part way
      leaves a working poc.
    - **A fixed-point check, `CHECK`:** the new `POC.EXE` compiles the
      same source again, and the two sets of objects must be the same.
      As in `vax-stages`, both run under one `SOURCE_DATE_EPOCH` (a
      logical name), so that the objects' creation times in their MHD
      records agree (`doc/developer/vax-object-language.md`); how to
      compare objects on VMS alone, without `tools/vax-objects.sh`'s
      DUMP/RECORDS on Unix (perhaps `DIFFERENCES` or `CHECKSUM` of each
      object), is to be found on the guest. Each compilation takes about
      45 minutes on the SIMH VAX, so `CHECK` doubles the time.
    - **It checks the process's quotas first:** poc compiling itself
      peaks at about 15.5 MB, and a low `PGFLQUOTA` makes it trap with
      `%X10000022` (POC2, 2026-10-16), so the procedure reads the quota
      and says what is needed before it starts, not an hour in.
    - **It prints its times,** as `BUILD.COM` does.
    - **Made and checked by the kit's tools:** `tools/bootstrap/
      make-vax-kit` puts it in the base kit beside `BUILD.COM` and
      `SETUP.COM` (from `tools/bootstrap/vax-kit/`), and `check-vax-kit
      -full` runs `@BUILDVIAOBJ CHECK` in its scratch tree, so every
      release checks it.
    - **Documented:** the VAX/VMS Guide's chapter 1 names it as a step
      after `@BUILD`, for a site that wants it; "Building poc from its
      source on VMS" leads with it, keeping the commands by hand as what
      it does; Appendix A lists it among the base kit's files; the kit's
      `README-VMS.TXT` names it.
    - **Released in 0.12.0,** not 0.11.1, whose kits are published
      without it; the 0.12.0 release notes say how to use it.
    Separate from `BUILD.COM` (rather than `@BUILD OBJECTS`), since
    `BUILD.COM` builds poc where there is none, and this one needs the
    poc it built.

    **Made, 2026-11-06/07** (the user's go-ahead, 2026-11-06), as
    proposed, with these findings and choices:
    - **`@BUILDVIAOBJ [CHECK|INSTALL]`:** one parameter, `INSTALL`
      doing the check too, so nothing is installed unchecked. It also
      refuses unless `[.SRC.DRIVER]POC.MOD` is there, and checks the
      new image's `-VERSION` before going on. `INSTALL` keeps `@BUILD`'s
      image as `[.BIN]POC-KIT.EXE` (once: a second `INSTALL` keeps the
      first), copies the new one as the next version of `POC.EXE`,
      which takes the old one's protection, and purges it.
    - **Comparing objects on VMS:** `DIFFERENCES` cannot do it, since its
      `$STATUS` is `%X006C8009` whether the files differ or not (found
      on the guest, 2026-11-06). The procedure compares each object, and
      `POC.COM`, by `CHECKSUM`'s `CHECKSUM$CHECKSUM` and by `EOF` and
      `FFB`, and counts that `[.OBJCHECK]` has as many objects.
    - **`SOURCE_DATE_EPOCH`:** the logical name when it is defined, else
      the time the procedure starts, worked out in DCL (days from the
      civil date by 400-year eras), the clock's time taken as UTC; on
      the guest it gave 1794008478 at 6-NOV-2026 23:41:18, which `date
      -u -d @1794008478` agrees with. The kit cannot carry the commit's
      time, since a kit made from a tarball has no git.
    - **The quota:** 60,000 pages of `PAGFILCNT` left (the heap is three
      quarters of it, and poc's peaks at about 16 MB). The guide's
      chapter 17 still said 90 MB, from before the memory work of
      2026-10-24; corrected. README.TXT also said `POC @FULL.ARGS`
      writes MACRO-32, which it does only with `-vax-macro32`; corrected.
    - **Documented** in README.TXT (a step 5), not README-VMS.TXT, the
      STARLET kit's, which has nothing to say of it; and in
      `tools/bootstrap/README.md`.
    - **`check-vax-kit -full`** runs `@BUILDVIAOBJ INSTALL` after its
      MACRO-32 fixed point, then `@SETUP`, `POC -VERSION` and the `-O2`
      KITHELLO with the installed poc; its default timeout is now 25,200
      seconds.
    - **Checked on the guest** (2026-11-06/07, POC's account, a scratch
      `[.BVOTEST]`, the kit from the working tree): it refused before
      `@BUILD` and refused `BOGUS` (`%X10000014`); `@BUILDVIAOBJ INSTALL`
      built `[.OBJBUILD]POC.EXE` in 14.5 minutes (859 s of CPU), found
      all 44 objects and `POC.COM` the same in `[.OBJCHECK]` (14 minutes,
      840 s), and installed it; poc so installed said its version and
      built and ran a program. `check-vax-kit -full` then passed on
      `0388813` (2026-11-07): the MACRO-32 fixed point, `@BUILDVIAOBJ
      INSTALL` (13.5 minutes, 809 s, and 13.5 minutes, 811 s), and
      KITHELLO from the installed poc, in about an hour in all. Released
      in 0.11.2.

12. The examples as source, for a VMS site with poc installed [done] (the
    user, 2026-11-15): a second kit of the VAX/VMS Guide's examples,
    `POC-EXAMPLES-SOURCE-<version>.COM` (`make examples-vax-source`,
    `tools/build-examples-source`), holds their Oberon-2 source rather
    than MACRO-32 poc wrote on Unix, so that a site can change a program
    and build it again with the installed poc, the foreign command `POC`,
    through its object back end. Its `BUILD.COM` builds each program
    whose `.EXE` is missing or older than its `.MOD` (or Shell's
    `.CLD`), by revision date, with the options the guide gives it
    (Fail `-TRAP-LOCATION`, Shell `SHELLCOMMANDS.CLD`); `@BUILD ALL`
    builds every one and `@BUILD NAME` that one. Run again, the kit
    unpacks only the files that are missing, so a changed source is
    kept. It is a release file beside `POC-EXAMPLES-<version>.COM` (`make
    dist`, `tools/release-files`). Both kits now also hold the User's
    Guide's coroutine programs `Queens` and `WordSets`, with `WordSets`'
    `memo.txt` and `words.txt`, which the VAX/VMS Guide names and which
    run there unchanged; in the MACRO-32 kit they link
    `COROUTINESWITCH.OBJ`, as `TaskMailbox` does.
    - **Checked on the guest** (2026-11-15, user TKB, poc 0.12.0
      installed, scratch directories since deleted): the source kit
      unpacked its files, `@BUILD` built all 21 programs, and again built
      none; the kit with `Queens` and `WordSets` added, run again there,
      kept the 23 files and unpacked the four new ones; after a line was
      appended to `HELLO.MOD`, `@BUILD` built just `HELLO`, `QUEENS` and
      `WORDSETS`. The MACRO-32 kit, in an empty directory, built all 23
      programs. `HELLO`, `QUEENS` and `WORDSETS` ran as the guides show
      from both.

13. Investigate: the collector turning off valgrind's error reporting
    while it collects [done] (the user, 2026-11-18; found in posockets and
    polibtls, putting their task tests under full memcheck now that
    bug 21 is fixed). The collector scans stacks conservatively, a
    coroutine's included, so memcheck reports the words it reads that
    were never written. Most of these reports are in `MarkCandidate`,
    which each project's `poc-gc.supp` suppresses. But when such a
    word happens to point at a live, unmarked block, the block is
    pushed and memcheck reports `Value8` in
    `GarbageCollectedHeap.DrainMarkStack` / `TraceBlock`. posockets'
    `TestFileServer` has 22 of these every run
    (`--track-origins`: stack allocations in `SocketTasks.Await` and
    `TestFileServer.Whole`), and it now needs a suppression file of its
    own (`test/TestFileServer.supp`).
    - The same `DrainMarkStack` report was thought a real bug elsewhere:
      a record copied whole from the stack into the heap carrying its
      uninitialised padding (pogeminilib, Phase 2). So the projects
      keep it out of their shared `poc-gc.supp`. That diagnosis was
      wrong: SROA had taken the record apart, and the words were
      `Take`'s spill slots, read by the stack scan
      (`doc/developer/collector-under-valgrind.md`).
    - The idea: wrap a collection in `VALGRIND_DISABLE_ERROR_REPORTING`
      / `VALGRIND_ENABLE_ERROR_REPORTING` (`rtl/llvm/valgrind.h`, as
      `Coroutines.c` already uses for bug 21). Or mark each word as
      defined before testing it as a candidate
      (`VALGRIND_MAKE_MEM_DEFINED` on a copy).
    - To investigate:
      - whether either change keeps memcheck reporting padding copied
        into the heap, which the program reads (outside the
        collector), while dropping the scan's own reports;
      - what it costs outside valgrind (the client requests are a few
        instructions when not under valgrind);
      - whether the projects' `poc-gc.supp` files and
        `TestFileServer.supp` can then go.
    - Done (2026-11-18): under valgrind the stack scan (`MarkFromStack`,
      and `MarkRange` for coroutines) reads each word through
      `GarbageCollectedHeap.c`'s `DefinedWord`, which copies it and
      marks the copy defined (`VALGRIND_MAKE_MEM_DEFINED`), so memcheck
      reports nothing the scan reads and still reports every other use
      of an undefined value; turning reporting off would hide errors
      during a collection too. `UnderValgrind` is asked once; natively
      GcBench runs 0.1% more instructions. `rtl/llvm/memcheck.h` is
      valgrind 3.27.1's. Fixture `llvm-gc-valgrind`; pogeminilib's
      `TestText` (whole-record copy restored) went from 700,877 errors
      to 0, posockets' `TestFileServer` from 977 to 0, with no
      suppressions. `doc/developer/collector-under-valgrind.md` has
      the account.
    - After a release with it: the projects drop their collector
      suppressions (`test/poc-gc.supp` in pofltk, pogeminilib,
      polibfyaml, polibtls, posockets and pounix, poDB's entries in
      `test/valgrind.supp`, posockets' `test/TestFileServer.supp`),
      and pogeminilib copies the record whole again and corrects its
      note about padding.

15. A `NEW` the heap cannot satisfy always traps, with hooks [done] (the
    user, 2026-11-20; found in podoc, `~/Repos/Oberon/podoc`, which is
    built with `-trap-heap-exhausted`). Decided with the user the same
    day. **Built 2026-11-30** on the branch `oom-hooks` (as "Built", at
    the end of this item, says), and run on the VAX guest (fixtures
    and suite); merged into `main` as `b41e4f9` and pushed the same
    day. rackhir passed it but for `llvm-gc-collect` (bug 36, fixed
    in the test). Replaces the first proposal of that day, kept below as the
    alternative considered.
    - **The need.** `-trap-heap-exhausted` makes the code generated
      after each call to `GarbageCollectedHeap.Allocate` test the result
      and trap 11 at that `NEW`'s line and column
      (`LLVMCodeGenerator.trapHeapExhausted`, `EmitHeapCheck`;
      `VaxCodeGenerator.trapHeapExhausted`). So it covers only the
      modules compiled with it. A `NEW` in an installed library built
      without it, the runtime's or the user's, still leaves NIL, and the
      program stops later with "NIL pointer dereference", away from the
      cause. podoc allocates much of its memory in Ropes, so its clear
      message depends on where the heap happens to run out.
    - **Shown with poc 0.15.0 on atla.** A test program with a 4 MB heap
      limit (`SetHeapLimit`): its own `NEW` gave "heap exhausted: NEW
      cannot allocate the block"; a `NEW` inside the installed Ropes
      gave "NIL pointer dereference"; Ropes compiled from source with the
      option gave the message. podoc on a 45 MB input gave the message,
      exit status 11, from one of its own `NEW`s.
    - **Decided: `Allocate` always traps.** It traps 11 itself whenever
      it finds no memory, in every program, so every `NEW` and
      `SYSTEM.NEW` is covered whatever its module was compiled with.
      That includes the early `RETURN 0` for a size below 0 or above
      `maxObjectSize` (an open array too large for any heap). The trap
      is a procedure of its own in the runtime,
      `GarbageCollectedHeap.OutOfMemory` (the user, 2026-11-20), not
      inline code, so a debugger can stop in it (see the traceback
      below).
    - **Decided: a list of hooks**, added with `AddOutOfMemoryHook` (the
      name the user chose, 2026-11-20). A library that keeps a cache can
      register a hook to free it without knowing what other libraries
      registered:
      ```
      TYPE OutOfMemoryHook* = PROCEDURE (size: SYSTEM.ADDRESS): BOOLEAN;
      PROCEDURE AddOutOfMemoryHook*(hook: OutOfMemoryHook);
      PROCEDURE RemoveOutOfMemoryHook*(hook: OutOfMemoryHook);
      ```
      - **The table.** The hooks are kept in a fixed table of 16
        entries (the user, 2026-11-20) in `GarbageCollectedHeap`, since
        the runtime cannot allocate when the heap is full. Adding to a
        full table is trap 21 (the user, 2026-11-30: 15 was chosen on
        2026-11-20 from the reference guide's table, which stops at 14,
        but 15 to 20 were taken already, the VAX's AST trap,
        `Coroutines`' and `Tasks`'), with the message
        "AddOutOfMemoryHook: the table of hooks is full", since a bare
        `HALT` prints nothing. Adding a
        hook already there, or removing one that is not, does nothing.
      - **The call.** When `Allocate` finds no memory after its final
        collection, it calls the hooks newest added first, passing the
        size asked for. A hook answers TRUE when it has made room (freed
        a cache and dropped its pointers, or raised the limit with
        `SetHeapLimit`); `Allocate` then collects and tries again. If
        that succeeds, the `NEW` succeeds; if not, the next hook is
        called. Each hook is called at most once per failing `NEW`. When
        every hook has answered FALSE, or there are none, the program
        traps. A hook may also not return: one that writes its own
        message and calls `Platform.Exit`.
      - **The hooks must not allocate.** `Allocate` called again while a
        hook runs traps at once, without calling the hooks, rather than
        recurse.
      - **Order.** The hooks run after `Allocate`'s final collection (so
        they see the heap as full as it is) and before the finalizers,
        which run at `exit` (`FinalizeAtExit`), as for every trap.
    - **Decided: `-trap-heap-exhausted` goes away entirely.** poc no
      longer accepts it (`Poc.Mod`, the two code generators'
      `trapHeapExhausted` and `EmitHeapCheck`, the users-guide and
      reference-guide text, the tests). A makefile that passes it fails
      on the release that removes it, so the release note says so; podoc
      drops it from its `POCFLAGS` and adds its hook in the same change.
    - **The documented contract changes.** reference-guide.md:696 says a
      `NEW` the heap cannot satisfy leaves NIL; that becomes trap 11
      always. A program that tests for NIL after `NEW` gets the trap
      instead, and must add a hook to recover. A release-note item.
    - **With item 16.** Item 16 decides when `Allocate` gives up; this
      item decides what happens then.
    - **podoc** will add a hook that writes "podoc: out of memory; set
      PODOC_HEAP_LIMIT (megabytes) higher" and exits 11.
    - **Decided: the traceback, ways 1 and 2.** A trap raised in
      `Allocate` is no longer at the `NEW`, so its message cannot name
      the site as the per-site check did. Today every trap is inline
      `write` and `exit` (`EmitTrapAt`); poc has no stack walking, and
      emits no `"frame-pointer"` attribute. What follows was read in the
      source; none of it has been tried.
      1. **Under a debugger.** With the trap in its own runtime procedure
         and `-g`, which links the runtime with debug information,
         `break GarbageCollectedHeap.OutOfMemory` in gdb or lldb gives
         the whole backtrace with source lines. A paragraph in
         users-guide §8, and in the reference guide's trap 11.
      2. **The caller's address in the message.** `Allocate` takes its
         return address with `llvm.returnaddress(0)` (declared as the
         collector already declares `llvm.eh.unwind.init`, if the
         intrinsic's constant argument passes through a `["C"]` call; to
         check) and the trap appends it: "heap exhausted: NEW cannot
         allocate the block (at podoc+0x4a3f10)". Under PIE the address
         is printed as an offset from the executable's base, found with
         `dladdr` (in the C library on glibc 2.34 and later and the
         BSDs, `libdl` before; to check on each). `addr2line -f -e podoc
         0x4a3f10` then gives the procedure, and with `-g` the line. It
         costs nothing until the trap. The address is in the procedure
         holding the `NEW` only if `NEW` calls `Allocate` directly; a
         `NEW` that goes through a helper would name the helper. To check
         in the IR.
      Not built: the site's "file:line:column" stored before each call
      under `-trap-location` (a store per `NEW`, only in modules compiled
      with the option, and the option it hung off is gone), and a full
      traceback with `backtrace` (`execinfo.h`; `libexecinfo` on FreeBSD
      and NetBSD, OpenBSD unknown; Oberon procedures come out as
      addresses without `-rdynamic`). A program's hook can do the latter
      if it wants.
    - **Decided: the VAX too.** `rtl/vax/GarbageCollectedHeap.Mod` has
      the same `Allocate` structure, so the trap, the hook table and the
      calls carry over. The failing `NEW`'s site comes from VMS's own
      symbolic traceback (the user, 2026-11-20). What follows was read
      in vax-vms-guide.md ("A fault and its traceback") and
      reference-guide.md's VAX/VMS trap paragraph, not tried.
      - **VMS prints a symbolic traceback itself.** A severe condition
        that no handler takes reaches VMS's last-chance handler, which
        prints the message and the calls newest first: module, routine,
        line and PC. poc's objects carry the traceback records (TBT
        DSTs) for this with no `/DEBUG`; a program built from MACRO-32
        gives poc's VAX symbols and no line. Better than Unix's address
        and `addr2line`, with no saved PC or link map needed.
      - **But traps don't signal today.** A poc trap on VMS writes its
        message and `$EXIT`s with `%X10000000 + 8*c + 2` (severity
        error, DCL's message suppressed), so no traceback is printed.
      - **So on VMS `OutOfMemory` calls `LIB$STOP`**, which prints the
        message and the traceback and ends the program; exit handlers,
        and so the finalizers, still run. The condition is
        `POC$_HEAPEXH`, from poc's own message file (item 17): VMS then
        prints "%POC-F-HEAPEXH, heap exhausted: NEW cannot allocate the
        block". Until item 17 is done, `LIB$_INSVIRMEM` ("insufficient
        virtual memory"), a system condition with a real message; poc's
        own number without a message file would print a "NOMSG" message.
        Either way the status is not the trap convention's
        `%X1000005A`: `LIB$STOP` makes the severity fatal.
    - **The alternative considered** (2cdad0b, the first proposal). When
      the main module is compiled with `-trap-heap-exhausted`, the `main`
      it defines sets a flag in `GarbageCollectedHeap` before any module
      body runs, as it already calls `Modules.Init` and records the stack
      base there (not in the main module's body: bodies run in import
      order, the main module's last, and the libraries' bodies allocate
      before it). With the flag set, `Allocate` traps 11 itself; the
      per-site check stays, for the location. Set aside because it keeps
      NIL as the default, which few programs handle, and because hooks
      let a program choose its message and recover, which a flag does
      not. A single hook with a setter returning the previous one, for
      chaining, was considered too, and set aside for the list: chaining
      by hand is easy for a library to get wrong.
    - **Still open.** On the VAX, the details of the message file (item
      17).
    - **Built** (2026-11-30, branch `oom-hooks`).
      - *LLVM.* `llvm.returnaddress` cannot be declared through `["C"]`:
        its argument must be an `immarg` constant, which a call's
        argument is not. So `Allocate` is in C now
        (`rtl/llvm/GarbageCollectedHeap.c`), a `noinline` wrapper that
        passes `__builtin_return_address(0)` to the Oberon
        `AllocateFrom`; it is not declared in the Oberon module, whose
        importers declare it themselves. `OutOfMemory` is in C too, so
        it is never inlined: it finds the object holding the address
        with `dl_iterate_phdr` (in the C library on Linux and the three
        BSDs; `dladdr` needs `libdl` before glibc 2.34), writes "(at
        <object>+0x<offset>)" and exits 11. Every `NEW` and `SYSTEM.NEW`
        calls `Allocate` directly, so the address is the `NEW`'s. A
        `NEW` in a hook writes "heap exhausted: NEW in an out-of-memory
        hook". `-trap-location` gives trap 11 no location now.
      - *VAX.* The same hooks; they run with `inHeap` clear and ASTs as
        `EnterHeap` left them. `OutOfMemory` is
        `LIB$STOP(LIB$_INSVIRMEM)`, called after `LeaveHeap`, once Out's
        and Err's lines so far are written (`POC_WRITE_LINES`): when the
        program had written nothing to SYS$OUTPUT, the traceback opened
        it and the exit handler's line was lost (bug 35). A `NEW`
        in a hook is `POC_TRAP` 11 with message 1, a full table
        `POC_TRAP` 21 (`PocRtl.mar`'s texts 35 and 36).
      - *Tests.* `llvm-heap-exhausted` (cases 0-9, both size models, no
        option), `llvm-pointer-traps` (`heapnil` became `heaphook`: a
        hook that drops a list and answers TRUE), `llvm-trap-location`
        (case 10 without a location), `vax-collector` (`CollectOut` and
        `HeapCeiling` run a hook at the ceiling instead of waiting for
        NIL), `poc-usage`. The VAX suite's `expected-vax-*` files
        (2026-11-30, from the guest's runs; reviewed by the user the same day):
        `llvm-heap-exhausted` (`%LIB-F-INSVIRMEM` and a traceback in
        cases 0, 1, 2, 4, 5 and 7, in the standard output too where
        nothing was written before; case 8 with no "(at ...)"),
        `llvm-trap-location` case 10, `toobig` and `heapfull`.
        `tools/vax-suite` masks a runtime module's traceback lines
        (routine and line, as "(a runtime routine)"), in the wanted
        output as in the guest's, so these files need not follow when
        `GarbageCollectedHeap.Mod` changes.
      - *Release notes.* `-trap-heap-exhausted` is gone, so a makefile
        that passes it fails; a `NEW` the heap cannot satisfy traps 11
        always, never leaving NIL, and a program that tested for NIL
        adds a hook instead (`GarbageCollectedHeap.AddOutOfMemoryHook`,
        trap 21 for a 17th); trap 11's message ends with the `NEW`'s
        place, and `break GarbageCollectedHeap.OutOfMemory` stops there
        in a debugger; on VAX/VMS it is `%LIB-F-INSVIRMEM` with VMS's
        traceback.

16. The collector thrashes at the heap ceiling [done] (the user, 2026-11-20;
    found in podoc). Proposed 2026-12-01 ("The proposal", below) and
    accepted by the user as written the same day; measured the same day
    ("Measured"), which found the cause elsewhere and adds part 0,
    accepted by the user the same day. Built 2026-12-01 ("Built",
    below), committed to `main` as `bc2c6e9` and pushed the same day;
    rackhir passed it (558 passed, 0 failed, the fixed point).
    - **What was seen.** podoc (poc 0.15.0, `-OC`, atla) converting a
      45 MB file to JSON needs a little more than the default 1 GB
      heap limit. It ran for 6 min 15 s, nearly all of it user time,
      before a `NEW` found no memory and the program stopped
      (`-trap-heap-exhausted`: trap 11, "heap exhausted"). pandoc took
      34 s and 2.9 GiB for the same file. Earlier, at 12 MB, before
      podoc's own memory fixes, two of its writers did the same for
      2 to 4 minutes before ending in a NIL trap.
    - **Why, from `rtl/llvm/GarbageCollectedHeap.Mod`.** When
      `TakeBlock` finds nothing, `Allocate` runs a full `Collect`, then
      `GrowAfterCollection`. At the ceiling `AddChunk` refuses, and the
      collection frees only what has died since the last one. So
      collections come every few allocations, and each marks and sweeps
      the whole of nearly 1 GB of live data. The program creeps forward
      until one request finds nothing even after a collection.
    - **What is wanted.** Give up early, so the program stops at once
      with "heap exhausted" (or NIL), not minutes later. For example,
      when the heap cannot grow and a collection leaves less than some
      fraction of the block area free (a few percent), count it, and
      after a few such collections in a row answer 0. Some collectors do
      the same (HotSpot's "GC overhead limit exceeded": more than 98% of
      the time in collection while freeing less than 2% of the heap).
    - **To decide with the user.** The threshold and how many
      collections in a row; whether it is on by default (item 15
      removes `-trap-heap-exhausted`, which it might have gone with);
      whether a program can set it, as it can `SetHeapLimit` and
      `SetChunkSize`; the VAX's collector, which has the same
      structure. The proposal below answers each, for the user to
      accept or change.
    - **What HotSpot does** (from its tuning guide and the
      hotspot-gc-use list, 2018; not read in HotSpot's source). A
      collection counts against the limit when more than
      `GCTimeLimit` (98%) of the time went to collecting and less than
      `GCHeapFreeLimit` (2%) of the heap is free after it;
      `AdaptiveSizePolicyGCTimeLimitThreshold` (5) such collections in
      a row throw "GC overhead limit exceeded", and one that does not
      count resets the run. `-XX:-UseGCOverheadLimit` turns it off.
    - **The proposal.**
      1. *The rule.* A collection that `Allocate` starts is *futile*
         when the heap did not grow after it (`GrowAfterCollection`'s
         `AddChunk` refused, by the ceiling or because `calloc`, or on
         the VAX `$EXPREG`, failed) and less than *p* percent of the
         block area is free after it (`blockAreaBytes -
         liveBytesAtLastCollection`). Futile collections are counted
         in a row; one that is not futile, or a chunk added, sets the
         count to 0. When the count reaches *n*, that `Allocate` gives
         up: it takes no block even if one is free, sets the count to
         0, and goes on as a request that found nothing does now: the
         out-of-memory hooks, newest first, and then trap 11. A hook
         that answers TRUE gets its collection as now, counted afresh.
         `Collect` called by the program is never counted.
      2. *Bytes, not time.* poc measures free space, not time: no
         clock is read, the answer is the same on every run and on
         both back ends, and the two say the same thing here. A
         collection traces the live data, and the program allocates
         until the free space is gone, so with *p*% free a collection
         traces about (100 - *p*) / *p* bytes for each byte the program
         gets: 49 at 2%, 19 at 5%.
      3. *The numbers.* *n* = 5, as HotSpot's. *p* chosen by measuring
         first: podoc's 45 MB conversion, with a temporary print of the
         free fraction and the time of each collection, shows where
         its 6 minutes go; *p* is then the smallest value that stops
         it within a few seconds of reaching the ceiling, HotSpot's 2%
         if that does. The record goes in this item.
      4. *On by default*, on both back ends. It changes only a program
         already at its ceiling with the heap unable to grow, and such
         a program almost always ends in trap 11 anyway, only later.
         One that would have crept through to its end now traps
         sooner; it can raise its limit (`SetHeapLimit`, from a hook
         too) or turn the rule off.
      5. *Settable*: `GarbageCollectedHeap.SetFutileCollectionLimit(
         freePercent, inARow: LONGINT)`, with `freePercent` 0 turning
         the rule off and values outside 0..99 and `inARow` < 1 left
         as they were; no option or environment variable (a program
         that wants one reads it itself).
      6. *The trap is item 15's*: status 11, the same message ("heap
         exhausted: NEW cannot allocate the block"), and on the VAX
         `LIB$STOP(LIB$_INSVIRMEM)`. A program can tell no difference
         but the time, and the hooks need none. The alternative, a
         message of its own ("5 collections in a row freed less than
         2% of the heap"), would need a reason passed to `OutOfMemory`
         and cannot be given on the VAX, whose message is VMS's.
      7. *The VAX* gets the same rule in `AllocateNow`, where it matters
         more: there `$EXPREG` is usually refused by the page file quota
         long before the 1 GB ceiling, and each collection is slow on
         the guest.
    - **Measured** (2026-12-01, proposal part 3). podoc at `1b48b44`,
      `-OC`, built by `main` at `f199862` with a temporary probe in
      `CollectAndTake` (each collection's time, block area, live bytes,
      growth), on MANUAL.txt (pandoc 3.10) ×150, 45,081,150 bytes,
      `--wrap=none -f markdown -t json`, on atla, under a 4 GB cap:
      - *As it is:* trap 11 after 606 s (6 min 15 s on 2026-11-20),
        1218 collections. The heap was not at its ceiling: the first 18
        collections, in 1.9 s, grew the block area to 682 MiB (live
        500 MiB); at collection 18 the growth `GrowAfterCollection`
        wanted (a block area twice the live data, 1000 MiB) passed the
        1 GB ceiling, so it took its fallback, one default chunk (241 KiB
        of block area), and did so after each of the next 1200
        collections, which each traced 0.7 to 1 GB in 0.4 to 0.6 s and
        left about 0.85% free (6 MiB, of which 0.25 MiB survived). The
        heap crept up by one chunk per collection until, at 963 MiB of
        block area, a 7.5 KB request found nothing.
      - *Growing to the ceiling* (a prototype: when the doubling is
        refused, add chunks up to what the ceiling leaves, each at most
        `maxChunkBytes DIV 2`, instead of one default chunk): trap 11
        after 8.1 s, 27 collections. Collection 19 took the block area
        to 964 MiB; free after each then fell 26%, 14%, 7.7%, 4.5%,
        2.8%, 1.9%, 1.4%, 1.1%, 1.0%, and the next request found
        nothing.
      - *That and the futile rule*, *p* = 2, *n* = 5: trap 11 after
        7.8 s, the rule giving up after collection 27, one collection
        before the request would have failed by itself.
      So podoc's 6 minutes were the fallback's creep, not collections
      at the ceiling; the futile rule alone would not have stopped it,
      since the heap grew after each collection. *p* = 2 stands: the
      free fraction passed through it on its way down, and a program
      whose garbage keeps it at about 1% for good (as the creep did)
      is what the rule is for.
    - **Part 0, proposed after the measurement.** `GrowAfterCollection`
      (both back ends; the VAX's has the same fallback): when the
      ceiling refuses the chunk it wants, it adds what the ceiling
      leaves, in chunks of at most `maxChunkBytes DIV 2`, and no
      longer one default chunk; when calloc (`$EXPREG`) refuses, it
      tries half as much, down to a default chunk. With it, "the heap
      did not grow" in part 1 means the heap is at its ceiling or the
      system gave no more. `llvm-gc-futile` gets a case for it: a
      program whose live data passes half its limit reaches the
      ceiling in a few collections, its `HeapBytes()` checked.
    - **Tests.** `llvm-gc-futile` (and a VAX twin with its
      `expected-vax`): a program with a small `SetHeapLimit` that keeps
      a growing list while it churns garbage, and a hook that prints
      `CollectionCount()` and answers FALSE: it traps 11 within a few
      collections of reaching the ceiling, the count bounded. A second
      run with `SetFutileCollectionLimit(0, 5)` reaches the hook only at
      true exhaustion, with many more collections. `llvm-gc-collect`
      section 6 and the heap-exhausted fixtures must pass unchanged.
    - **Documents.** The collector's header comment (THE POLICY) in
      both back ends, the Reference Guide
      regenerated (`tools/rtl-reference update`), the User's Guide's
      words on the heap limit, `doc/developer/language-extensions.md`'s
      "Pointers, `NEW` and the runtime" and AGENTS.md's summary of it,
      and a release-note item.
    - **Built** (2026-12-01), on both back ends as proposed, parts 0-7.
      - `GrowBy`, new in each `GarbageCollectedHeap`, is part 0:
        `GrowAfterCollection` asks it for the growth it wants, and when
        that one chunk is refused it adds what the ceiling leaves in
        chunks of at most `maxChunkBytes DIV 2`, a refused one asked
        again at half its size while that is at least a default chunk.
      - The rule is `CollectAndTake`'s (the VAX's `AllocateNow` now
        calls a `CollectAndTake` of its own): a collection counts only
        if it ran (`CollectionCount` moved), and "the heap did not
        grow" is the block area unchanged by `GrowAfterCollection`.
        Every chunk added resets the count. The free fraction is
        compared as `free < blockAreaBytes DIV 100 * p`, since
        `blockAreaBytes * 100` could overflow a 32-bit address.
      - `llvm-gc-futile` (cases 0-2, both size models): a 2 MB ceiling
        of 2 KB chunks, a growing list with seven garbage records per
        record kept. Its hook prints facts rather than counts, so that
        one expected output serves every host: whether the ceiling came
        within 12 collections of the heap passing half of it (6 on
        x86-64; 94 with the old growth, checked by putting it back),
        and whether the records made between the last two collections
        were 50 or more ("room left", the rule on) or fewer ("no room
        left", the rule off, and with out-of-range settings, which
        leave it off). Its VAX twin is its lines in
        `test/vax-suite.list`.
      - Release-note item: "A `NEW` at the heap's ceiling gives up
        sooner: the heap now grows to its ceiling at once instead of a
        chunk per collection, and five collections in a row that leave
        under 2% free end in the out-of-memory hooks and trap 11
        (`GarbageCollectedHeap.SetFutileCollectionLimit`)."

18. `-verbose` shows the files poc reads and writes [done] (the user,
    2026-12-03: "more visibility into what poc is doing while it is
    compiling"). Made on the branch `verbose` and merged into `main`
    on 2026-12-03; the gate passed on atla, cymoril, artos and alerik,
    with `check-install`.
    - **Decided with the user.** One `-verbose` prints `poc: reading
      <path>` for every Oberon source and `.sym` file poc reads, every
      time it does (an import's `.sym` is read again for each module
      that imports it), and `poc: writing <path>` for each `.sym` it
      writes. A second `-verbose` also prints every command poc hands
      to the shell, before running it: clang's and the link's, as
      before, and the helpers too, `clang -dumpmachine`, `clang
      --version`, `nm -P`, and the shell commands that make library
      directories and install a library (`mkdir`, `cp`, `rm`). Until
      now one `-verbose` printed clang's commands and the link only.
    - **How.** `Diagnostics.verbosity` (0, 1 or 2) with `ReportFile` and
      `ReportCommand`, so that the front end, both back ends and the
      driver can report; `LLVMToolchainDriver.verbose` and
      `LLVMBackEnd.SetVerbose` go. `-verbose` is no longer LLVM-only:
      `-target vax-dec-vms` and poc on VMS take it (the VMS objects'
      `COPY` is the one command there).
    - **Tests.** The fixtures that read clang's commands give
      `-verbose -verbose`, and count only lines starting `clang`; new
      fixture `poc-verbose` (both levels, `-check`, `-compile` and the
      VAX target), left out of `check-opt2` and `check-lto` with the
      other VAX-target fixtures.
    - Release-note item: "`-verbose` lists the Oberon source and `.sym`
      files poc reads and writes; `-verbose -verbose` also prints every
      command poc runs (what one `-verbose` printed before, and the
      probes and shell commands around it). Any target."

19. `poc -show-module`, as voc's `showdef` [done] (`000-todo.org`'s
    `pocdef`; the user, 2026-12-03: "a small driver command that finds a
    module's .sym, from source or from a library on the path, and prints
    it"). A `.sym` is already textual and DEFINITION-like, chosen partly
    so that a `showdef` would come for free (`PLAN.md`, "Module interface
    mechanism"). Made on the branch `show-module`.
    - **Decided with the user.** A poc command, `poc -show-module
      <module>`, beside `-show-interface <file>`, not a separate program.
      The module is looked for as an import is: a library on the library
      path that has it first, else its source (`<M>.Mod` or `<M>.mod`) in
      the current directory or on the import path, checked fresh, else
      its `.sym` there. The output is what `-show-interface` prints: only
      what is exported, no hidden fields, a procedure's heading once.
      The name's case does not matter, on every system (the user,
      2026-12-03, after asking whether it was worth doing on VMS, where
      DCL capitalizes an unquoted argument): a file spelt as given wins,
      else the first whose name is the module's but for case, in the
      same order, and the module is shown under its own name. The rule
      that no two file names differ only in case keeps that unambiguous.
    - **How.** `Poc.ShowModule`: a source module is parsed and checked as
      `-show-interface` checks one (`SetCheckTarget`: its imports from
      libraries and `.sym` files only), a `.sym` with the interface
      parser, as `ResolveImport` reads an import; both are printed by
      `ModuleInterface.Show`. Nothing is written. A name that is not an
      identifier (a file name) is refused, pointing at `-show-interface`;
      a module not found gets `ExplainMissingModule`'s notes, for which
      `Diagnostics.Note` leaves out `:line:column` at line 0; a file
      declaring another module is an error. `-target vax-dec-vms` takes
      it, folding for the VAX's word size, as `-show-interface` does.
      For the case: on VMS, file names (and so `.owner` lookups) ignore
      case already, so only the module-name check needed `CAP`; elsewhere
      `ModuleNameIgnoringCase` has the shell list the libraries' tuple
      directories, the interface directory, the current directory and the
      import path (Files cannot read a directory), takes the first stem
      that matches but for case with `.owner`, then `.mod`/`.Mod`, then
      `.sym`, and the lookup is made again with that name. A listing
      primitive in `Directories` to replace the shell is `PLAN.md`'s
      "Ongoing library enhancements" 9.
    - **Tests.** New fixture `poc-show-module` (a library before source,
      source, a `.sym` alone, the VAX target, the errors, each of the
      first three by a name in another case), left out of
      `check-opt2` and `check-lto` with the other VAX-target fixtures;
      `poc-usage` and `poc-output-streams` have the help's new line.
    - Release-note item: "`poc -show-module <module>` prints a module's
      interface by its name, from a library on the library path or its
      source or `.sym` in the current directory or on the import path, its
      name in any case, as voc's `showdef` does."

21. Compiling faster, most of all on VAX/VMS [done] (added 2026-12-05, from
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

    Closed 2026-12-08 (the user): every candidate planned on 2026-12-06
    is done, and bug 45, which candidate I brought on, is fixed
    (`e9be0761`; rackhir passed `3d0e11e3`). What is left of steps 4
    and 5 (better VAX code, the VMS collector's starting size,
    `-vax-macro32`'s memory) is `PLAN.md`'s item 22.
    `doc/developer/performance-comparisons-after.md` measured the result
    against 0.17.0 (medians of three runs): on the guest the
    400-function program compiles in 16.4 s of CPU, not 88.9 (5.4×
    faster), "hello" in 0.21 s, not 3.30 (16×), and its program runs
    4.5% faster; poc compiling its own 0.17.0 source takes 99.9 s, not
    772.9 (7.7×). On atla poc's own work is 13% faster and `-opt 0`
    compiles 6-12% faster; with bug 45 fixed the 400-function program's
    `-opt 2` compile takes 2.4 s (0.17.0 1.9 s), and its program runs
    14% faster.
    - Release-note item: "poc compiles much faster on VAX/VMS: on the
      SIMH MicroVAX 3900, "hello" in 0.21 s of CPU instead of 3.3 s, a
      10,000-line program in 16.4 s instead of 88.9 s, and poc itself in
      100 s instead of 773 s. On every target poc reads each imported
      interface once a run. The VAX back end writes faster code for
      `IN`, `ODD`, `IS`, `HUGEINT` comparisons and `DIV`/`MOD` by a
      power of two, and its collector grows the heap to twice the live
      data. In the LLVM back end what a module does not export gets
      internal linkage: at `-opt 2` poc's own text is 7.9% smaller."

28. A setting for the collector's growth factor (found by poroff's
    Phase 14.3, the user, 2026-12-15) [done]: after a collection,
    `GrowAfterCollection` grows the heap until its block area is twice
    the live data. That headroom is most of the memory poroff takes
    beyond the C reference's: over poroff's corpus, on atla, its tools
    took 1.44 times the reference's peak resident memory. troff set
    heirloom-doctools' `doc/troff` in TeX Gyre with 6.8 MB of live data,
    a 16.7 MB heap and 19.4 MB resident, where the C took 10.7 MB. The
    proposal: `GarbageCollectedHeap.SetGrowthFactor(percent)`, beside
    `SetChunkSize` and `SetHeapLimit`, giving the block area after a
    collection as a percentage of the live data (200 by default, as
    now; at least, say, 125). A program that cares more about memory
    than time (poroff's troff, a VMS process with a small quota) could
    take 150 and pay in more collections. Not measured: what 150 would
    cost poroff in time and save in memory; try it on poroff's corpus
    with `tools/timecorpus` and `tools/memcorpus` once it exists.

    Built 2026-12-15: `GarbageCollectedHeap.SetGrowthFactor(percent)`
    in both runtimes, 125..1000 per cent, other values leaving the
    setting as it was, taking effect at the next collection.
    `GrowAfterCollection` grows the block area to the live data times
    the factor, computed as `live DIV 100 * percent + live MOD 100 *
    percent DIV 100` so that it cannot overflow on a 32-bit machine.
    Fixture `llvm-gc-growth` (also in the VAX suite): the heap after
    20000 kept records stays within factor..1.25 factor of the live data
    at the last collection, for 200, 150 and 400, and values out of
    range leave 150.

    Measured on poroff, 2026-12-15 (atla, a scratch copy reading the
    factor from the environment; poroff's `PLAN.md`, Phase 14.3, "The
    collector's growth factor"): over the corpus (`tools/memcorpus`),
    poroff's peaks summed to 1.33 times the reference's at 200, 1.32 at
    150 and 1.30 at 125; troff's sum fell 1.0% and 3.7%, dpost's 1.4%
    and 4.1%, nroff's not at all, since most runs never grow the heap
    past its first chunk. On one large document the setting pays: troff
    on heirloom's `doc/troff` peaked at 20.0 MB at 200 and 16.0 MB at
    150, for 2.3% more instructions (125: 16.2 MB, 3.4% more). dpost
    paid 11 to 26% more instructions for 1 to 2 MB, and on `doc/just`
    peaked higher at 150 than at 200. The user's choice: poroff keeps
    the default for every tool.

29. The collector's settings from the environment [done] (the user,
    2026-12-15, after item 28 was measured on poroff). Proposed: whoever
    runs a program can change its collector's settings without
    rebuilding it, as Go's `GOGC` does. `GarbageCollectedHeap`'s body
    reads one name per setting: on POSIX an environment variable
    (`getenv`), on VMS a logical name (`$TRNLNM` through `LNM$FILE_DEV`,
    so a process, job, group or system definition). Decided (#1b #2a
    #3a):
    - Every setting a user would change: the heap limit, the chunk
      size, the growth factor and the futile-collection limit, each
      under its own name.
    - The name wins: a setting it gave is kept when the program calls
      the setter (that call is ignored), since whoever runs the program
      has the last word.
    - On VMS a logical name, not a DCL symbol.
    Decided too (#1a #2b #3b #4b):
    - The names: `POC_HEAP_LIMIT`, `POC_HEAP_CHUNK`, `POC_HEAP_GROWTH`,
      `POC_HEAP_FUTILE` ("freePercent,inARow", e.g. `2,5`) and
      `POC_HEAP_MARK_STACK` (the mark stack's capacity in entries).
    - A value out of range or unreadable is ignored, with a one-line
      warning on standard error naming it.
    - The limit and the chunk in bytes, or with a `K`, `M` or `G`
      suffix (`POC_HEAP_LIMIT=512M`).

    Built 2026-12-15: `GarbageCollectedHeap`'s body, after its defaults,
    reads the five names (`ReadEnvironment`) and records each setting
    one gave in `fromEnvironment`, which the five setters check. LLVM
    reads them with `getenv`; the VAX runtime with `POC_TRNLNM` through
    `LNM$FILE_DEV`, case ignored, every string of a search list joined
    with commas (DCL makes `DEFINE POC_HEAP_FUTILE 2,5` a list of two).
    Ranges: the limit 1 byte or more, the chunk 1K..256M, the growth
    125..1000, the futile limit 0..99 then 1..2147483647, the mark stack
    1 entry up to what an address can hold. A warning (`write` to
    descriptor 2, `SYS$ERROR` on VMS) quotes at most 64 characters of the
    value. Fixtures `llvm-gc-environment` (both size models: each name
    taking effect and winning over the program's call, `K`/`M`/`G` in
    either case, bad values warned of and ignored) and
    `vax-gc-environment` (the same program on the guest, with
    `DEFINE/USER_MODE`, passed both ways).

30. Large arrays and records copied by `memmove`, not as one LLVM value
    (found by podoc's tests on FreeBSD arm64, the user, 2026-12-22)
    [done]: poc 0.21.0 copies an array of a known size, such as an
    `ARRAY 4096 OF CHAR`, as `load [4096 x i8]` and `store [4096 x i8]`.
    LLVM splits each into 4096 values of a byte, and its instruction
    combining and selection then take time far out of proportion. podoc's
    `PdLoutFonts` (528 lines, under `-OC`) has seven such copies.
    - **Measured** on Linux x86-64 with clang 22.1.8, on that module's
      `.ll` as poc wrote it on FreeBSD arm64: `clang -O2` takes 32 s for
      x86-64 and was stopped unfinished at 55 s for arm64, at `-O1` too;
      `-O0` takes 0.2 s for arm64. In the x86-64 run
      `-ftime-report` puts most of it in "DAG Combining 1" (19 s) and
      `InstCombinePass` (8 s). On FreeBSD arm64 itself, with clang
      19.1.7, the module took about 30 minutes in podoc's `-O2` build and
      was still compiling after 92 in its `-OC` one.
    - **With the seven pairs replaced by hand** by `llvm.memmove`, the
      same file takes 0.14 s for each target. Only the time to compile
      was measured: the object was not run.
    - **The proposal**: where the LLVM back end copies an array or record
      by an aggregate load and store, call `llvm.memmove` with its size
      instead, as it does already for open arrays and `SYSTEM.MOVE`.
      `memmove` and not `memcpy`, since source and destination may
      overlap or be the same. To settle: whether small ones keep the load
      and store (and below what size), which LLVM may do better by, and
      which other places make an aggregate value (value parameters,
      function results, constants).
    - **Tests**: a fixture that a large array's assignment and value
      parameter give no aggregate load in the `.ll`, `make check`, and
      the time to compile podoc and poroff before and after.
    - **When**: poroff 0.1.0 and podoc 0.5.0 are about to be released,
      and their notes will name a poc. A new poc means building every
      library again on each host, so decide first whether it goes in
      before them. **Decided** (the user, 2026-12-22): poc 0.22.0, with
      this, is released before podoc, poroff and polout.
    - **Built 2026-12-22** (`f57d3154`):
      - An array or record of more than 16 bytes is copied by
        `llvm.memmove`; a smaller one is still a load and a store. The
        limit is the one `x-` parameters have (`IsLargeStructure`).
      - A value parameter of that size was an LLVM value too, in the call
        and in the procedure's signature. It is now passed by address, and
        the procedure copies it on entry (`CopiedByCallee`), as the VAX
        back end does and as open arrays were already. An external
        procedure's value parameter is unchanged. Function results cannot
        be structured, and constants were already globals.
      - So an object with such a parameter does not link correctly with
        one from an earlier poc, and nothing detects it but the version
        a library records: **the next release must have a new version
        number**, and until then a development poc must not use libraries
        the released 0.21.0 built.
      - The actual is read when the procedure is entered, after every
        argument has been evaluated: in `P(a, F())`, a change `F` makes to
        a large `a` is now seen. The report gives no order.
      - **Measured** on Linux x86-64, clang 22.1.8 at `-O2`, `PdLoutFonts`
        under `-OC`: 27 s before and 0.12 s after for x86-64, 87 s and
        0.13 s for FreeBSD arm64.
      - **Whole builds**, poc 0.21.0 and `b83c1639`: on Linux x86-64
        podoc takes 46 s and 11 s under each size model, and poroff (`-OC
        -lto`) 49 s and 48 s. On FreeBSD arm64 (emulated) podoc now takes
        213 s under `-O2` and 211 s under `-OC`, the two built at once,
        where the one module had taken 30 and over 92 minutes, and poroff
        701 s, with no time from before to compare. podoc's tests under
        both models and poroff's pass on Linux, built with the new poc.
      - Fixture `llvm-large-copies`.

34. poc on VAX/VMS runs the DCL procedure it writes (the user,
    2026-12-24) [done]. Before, `POC HELLO.MOD` wrote `HELLO.COM` and
    stopped, and the user typed `@HELLO`; on Unix the same command makes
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
    - **Checked** 2026-12-25: the gate on atla, cymoril, artos and alerik
      for steps 3 to 5, and `fcd0b043`, with all six, on rackhir. On the
      guest: `vax-poc`, `check-vax-kit -full`, `vax-stages` with objects
      and the examples' source kit. Not run there: `vax-stages -way
      macro32`, and all but two fixtures of `vax-guest-poc`.
