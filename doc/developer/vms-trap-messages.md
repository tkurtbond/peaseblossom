# VMS messages for poc's traps: the build plan

The plan for item 17 of `PLAN.md`'s "Ongoing implementation
enhancements": a VMS message file, so that a poc trap's status on
VAX/VMS has a message in a facility of poc's own. `PLAN.md` holds the
decisions made with the user (2026-12-01); this document says what
changes where. Its open points were settled on 2026-12-01 by a probe on
the SIMH guest (section 8, "What the probe showed").

## 1. The message source

- **`rtl/vax/PocMsg.msg`** holds the message source, beside `PocRtl.mar`.
  - Its `.TITLE` is `POCMSG`, so `MESSAGE` writes `POCMSG.OBJ`; the
    probe's source (section 8) was this file, with `HEAPEXH` an error.
  - It has messages 2-21, named `POC$_INDEX` .. `POC$_HOOKFULL`, under
    `.FACILITY POC,1292 /PREFIX=POC$_`, `.SEVERITY ERROR` and `.BASE 2`.
  - `HEAPEXH` (11) alone is `/FATAL`: `LIB$STOP` signals it as fatal
    whatever its severity, so the message file says what VMS prints
    (`%POC-F-HEAPEXH`) and what `$STATUS` holds.
  - `BADLEN`'s text follows the `length-message` branch ("Too many, or
    zero or negative number of, elements in dynamic array") if that branch
    goes in first.
  - No file name in `rtl/vax` differs from it only in case (bug 37's
    rule).
- **Statuses become constants of their own.** The runtime's assembly
  sources gain a header of constants beside their status code:
  - `POC_STATUS_BASE = ^X0D0C8000`, the facility in bits 16-26 plus bits
    15 and 27, as `MESSAGE` writes them (`POC$_INDEX` is `%X0D0C8012`);
  - `POC_HALT_BASE = 256`;
  - `POC_INHIBIT = ^X10000000`, bit 28, set when a trap `$EXIT`s, so
    that a trap's status is `%X1D0C8000 + 8*c + 2`.

  `PocRtl.mar` and `CoroutineSwitch.mar` each get them.
  `rtl/vax/GarbageCollectedHeap.Mod` gets its own Oberon constant for
  `POC$_HEAPEXH`, because an Oberon module cannot take a message symbol's
  value (an absolute global symbol is not storage). A fixture checks all
  three against `PocMsg.msg` (section 5).

## 2. The trap path: what changes in the runtime

- **`rtl/vax/PocRtl.mar`, `POC_TRAP`** (its `40$`):
  - now: `ASHL #3,R2,R2; BISL3 #^X10000002,R2,R0`;
  - after: `8*c + POC_STATUS_BASE + 2 + POC_INHIBIT`.

  The message written to `SYS$ERROR` first is unchanged (choice A). Its
  header comment gets the new formula.
- **`POC_HALT`:**
  - 0 stays `SS$_NORMAL`;
  - c in 1..255 becomes `8*(256+c) + POC_STATUS_BASE + 2 + POC_INHIBIT`.

  `Files`' `HALT(99)` (`PocRtl.mar` near line 1609),
  `Platform.Halt` (`Platform.Mod:1040`) and `Modules.Halt` all go
  through `POC_HALT` and need no change of their own.
- **`rtl/vax/CoroutineSwitch.mar`:** `POC_COROUTINE_START` exits with
  trap 16's new status in place of `^X10000082`.
- **`rtl/vax/GarbageCollectedHeap.Mod`:** `OutOfMemory`'s `LIB$STOP`
  takes `POC$_HEAPEXH` in place of `insufficientVirtualMemory`
  (`LIB$_INSVIRMEM`), with that constant's comment updated. VMS then
  prints `%POC-F-HEAPEXH` and its traceback after poc's own line, and
  the program's status is `%X1D0C805C` (fatal, bit 28 set).
- **Anything else that makes a status:** `grep` finds no other place in
  `rtl/vax`, `src/back/vax` or `tools`. The code generator only calls
  `POC_TRAP` and `POC_HALT`. Two things stay as they are:
  - `BUILD.COM`'s own `EXIT %X10000014` is the kit's usage error, not a
    trap;
  - `tools/vax-runtime-stub.mar` is the debugger stand-in.
- **The message object is linked in by a reference.** `PocRtl.mar` names
  one message symbol (`.EXTERNAL POC$_INDEX`, used once, e.g. in a
  `.LONG` of the table that `POC_TRAP` already has). A LINK against
  `POCRTL.OLB` then takes `POCMSG` in by itself, as it takes `POCRTL`.
  The probe linked the messages both ways, from an object library and
  in a shareable image, and both worked (section 8).

## 3. The build: every place that assembles `PocRtl.mar`

Each place below that runs `MACRO POCRTL.MAR` also runs `MESSAGE
POCMSG.MSG` and links `POCMSG.OBJ` wherever it links `POCRTL.OBJ`.

**Libraries (`poc -library`):**
- `PocMsg.msg` becomes a new kind of library member, a message part:
  - `Poc.Mod`'s member handling takes `.msg` beside `.mar`;
  - the manifest gets a line `message <name>` (`Libraries.Mod`, beside
    `part`), which the reader, the writer and `-install-library`'s file
    list all learn;
  - `VaxToolchainDriver.WriteLibraryProcedures` writes `$ MESSAGE
    <NAME>.MSG` after the parts' `MACRO`, inserts `<NAME>.OBJ` into the
    `.OLB`, and puts it in the shareable image's `/INCLUDE` list.
- A library from an older poc has no `message` line and still reads.
  Installing a new `POCRTL` over an old one is a manifest change, like
  0.10.1's.

**Makefile:** `GNUmakefile`'s `VAX_RTL_SRCS` gains `rtl/vax/PocMsg.msg`,
so it reaches the `POCRTL.library` rule and the kits' prerequisites.

**`-build`'s procedure:** `WriteBuildProcedure` (`VaxToolchainDriver`,
around lines 423 and 489) takes `POCRTL.OBJ` from `POC$RTL` when no
`POCRTL` library is used. It takes `POCMSG.OBJ` from the same place too.

**The kits** (`tools/bootstrap/make-vax-kit` and `vax-kit/*.COM`):
- `make-vax-kit` copies `PocMsg.msg` as `POCMSG.MSG` to `[.KIT]`,
  `[.KIT.OBJCONVERT]` and `[.SRC.RTL]`, beside `POCRTL.MAR`;
- its awk takes `message` lines from the manifest;
- `BUILD.COM` runs `MESSAGE` before `@POC.COM` and before
  `OBJECTCONVERT.COM`, and deletes `POCMSG.OBJ` with the rest;
- `BUILDVIAOBJ.COM` does the same;
- `check-vax-kit` checks for the file;
- `README.TXT` and the guide's table of the kit list `POCMSG.MSG`.
- **A message image for DCL.** A program's own message section goes
  away when it exits, so DCL's `F$MESSAGE($STATUS)` gives `NOMSG` for a
  trap's status unless a message image is loaded. The kit therefore
  also links `POCMSG.OBJ` alone as a message image, `POCMSG.EXE`
  (`LINK/SHAREABLE`), installed beside `POCRTL.EXE`, and `SETUP.COM`
  runs `SET MESSAGE` on it. `SET MESSAGE` lasts for the process, so a
  site that wants it at every login runs `@SETUP` from `LOGIN.COM`, as
  it does for the `POC` command now. `make install-vax`'s and the
  packages' file lists gain `POCMSG.EXE` where they name the kit's
  images.

**The test and stage tools:** these copy `PocRtl.mar` to the guest
themselves, so each also copies `POCMSG.MSG` and runs `MESSAGE` next to
its `MACRO`:
- `tools/vax-suite` (lines 96, 237 and 241);
- `tools/vax-guest-poc` (181, 249);
- `tools/bootstrap/vax-stages` (107, 152; its "MACRO only for
  POCRTL.OBJ" check also allows `MESSAGE`);
- `tools/vax-objconvert` and `.tcl`;
- `tools/build-examples` (86, 116);
- `test/vaxfixture.sh` (263: `PocMsg.msg` joins the files it does not
  treat as a module's).

Phase 18's "no MACRO but `PocRtl.mar`'s" becomes "and no MESSAGE but
`PocMsg.msg`'s", worded so in `vax-stages` and in the guide's account
of building poc from its own objects.

## 4. Status checks in the tests

- **`tools/vax-suite`, `exit_status`:** a status `%X1D0C8xxx` or
  `%X1D0C9xxx`, with or without bit 28, maps to `n = (s & 0x7FF8) / 8`.
  Below 256 it is trap n; otherwise it is `HALT` n−256. Both give the
  exit code LLVM has, so `expected` files that hold an exit code do not
  change.
- **The suite's `expected-vax-*.status` files** (20). Only those that
  hold a poc status change: `llvm-pointer-traps/heapfull`'s
  `%X10158214` becomes `POC$_HEAPEXH` with bit 28 set, and any other
  trap or halt status among them. A fault's status (`%X100004B4`)
  stays. They are regenerated, with new ";;" notes for the user's
  review.
- **The fixtures with their own `status()` helper:**
  - `vax-traps`, `vax-assert`, `vax-err`, `vax-out`, `vax-pointers`,
    `vax-procedure-values`, `vax-nested`, `vax-var-records`,
    `vax-type-bound`, `vax-byte-params` and the rest that `grep
    0x10000000` finds: the helper's formula changes;
  - their `output.expected` / `guest-*.expected` change with it, and
    the user reviews them. `vax-build`, `vax-files`, `vax-open-arrays`,
    `vax-size-model-oc` and `vax-out`'s `guest-*.expected` are among
    them.
- **The `.mar`/`.image` files to regenerate, for the user's review:**
  `CoroutineSwitch`'s are hand-written, so it has none. These change:
  - `GarbageCollectedHeap`'s `expected-vax*.mar` and `.image` (the new
    constant);
  - its importers' keys, as item 16 had.

## 5. New fixtures

- **`vax-message-file`** (on the host, no guest). It checks that
  `PocMsg.msg` agrees with the rest:
  - message n is the trap table's trap n, for 2..21, by name and by text
    from `reference-guide.md`'s table;
  - the facility is 1292;
  - `PocRtl.mar`'s, `CoroutineSwitch.mar`'s and `GarbageCollectedHeap`'s
    constants give the statuses the formula gives.
- **`vax-trap-messages`** (on the guest). A program traps and halts; the
  DCL after it prints:
  - `F$MESSAGE($STATUS)`;
  - `($STATUS .AND. %X7FF8) / 8`;
  - for every code 2..21 and one `HALT`, VMSLIB's
    `Conditions.Message` (`$GETMSG`).

  It is linked once against the shareable `POCRTL.EXE` and once against
  `POCRTL.OLB`; both ways must print the same. `HALT(5)` prints
  `%NONAME-E-NOMSG`. It runs once with `POCMSG.EXE` loaded by `SET
  MESSAGE`, where `F$MESSAGE` gives poc's text, and once without, where
  it gives `NOMSG`.

## 6. Documents

- **`doc/reference-guide.md`:** the VMS status formula, the DCL
  procedure's `.AND. %X7FF8` and the "below 256 a trap" rule, and trap
  11's `%POC-?-HEAPEXH` in place of `LIB$_INSVIRMEM`.
- **`doc/vax-vms-guide.md`:**
  - the statuses;
  - `F$MESSAGE`, `POCMSG.EXE` and `SETUP.COM`'s `SET MESSAGE`;
  - the kit's table, with `POCMSG.MSG`;
  - the "objects with no MACRO" account.
- **`doc/developer/vax-macro32-backend.md`:** section 14 item 10 (trap
  statuses), the runtime's file list, section 18 (a library's message
  part in `_build.com`) and section 21 (the kit).
- **`doc/developer/language-extensions.md`, "What traps":** the VAX
  statuses and trap 11's condition.
- **`doc/developer/coroutines.md`, `tasks.md`, `vax-object-language.md`
  (section 17), `vms-sdl-interfaces.md` and `vms-memory-results.md`:**
  each names `%X1000...` statuses. Change them where they describe the
  current behaviour; leave a dated record as it is.
- **`AGENTS.md`:** "Pointers, `NEW` and the runtime" (`LIB$_INSVIRMEM`
  becomes `POC$_HEAPEXH`) and the Phase 17/18 lines on the kit.
- **The release note (the RPM's `%changelog`):** an incompatible change
  for DCL procedures that read `$STATUS` (`%XFFF8` becomes `%X7FF8`, and
  halts move to 256 and up).
- **`PLAN.md`:** item 17 marked [done], and bug 35's note that a trap
  before any output loses Out's line, where it touches `POC$_HEAPEXH`.

## 7. Order of the steps

1. Run the probe and settle what was left open (done 2026-12-01;
   section 8).
2. Add `PocMsg.msg`, the library message part (driver, manifest,
   `_build.com`) and its make, kit and tool rules. Statuses are not yet
   changed, so the suite still passes, only now with the messages linked
   in.
3. Change the runtime's statuses, `exit_status`, the fixtures' helpers
   and their expected files; regenerate for review.
4. Add the two new fixtures; update the documents.
5. Gate: `make check` on atla, `check-stage1` on the three BSD VMs, the
   VAX suite, `vax-stages` (both ways), and `check-vax-kit` with a kit
   `@BUILD` on the guest. rackhir follows separately, though nothing here
   depends on the architecture.

## 8. What the probe showed (2026-12-01)

The probe (`I17PROBE.COM` and its programs, on the SIMH guest, VMS
5.5-2H4) assembled the message source above, linked a small runtime
that refers to it, and checked these, each from an object library and
from a shareable image:

- **The numbers.** `MESSAGE` sets bits 15 and 27, and `.BASE 2` gives
  the numbers wanted: `POC$_INDEX` is `%X0D0C8012`, `POC$_NILREF`
  `%X0D0C8022`, `POC$_HEAPEXH` `%X0D0C805A` (as an error), `POC$_RANGE`
  `%X0D0C8072` and `POC$_HOOKFULL` `%X0D0C80AA`.
- **Inside the running program, both ways.** `$GETMSG` of `%X0D0C8022`
  and of `%X1D0C8022` (bit 28 set) both give "%POC-E-NILREF, NIL
  pointer dereference"; `$PUTMSG` of `POC$_RANGE` prints its text; and
  `HALT(5)`'s `%X1D0C882A` gives `%NONAME-E-NOMSG`. The object library
  and the shareable image behave alike, so the object library route
  (section 2's reference) is enough, and `POCRTL.EXE` needs no separate
  message image of its own.
- **`LIB$STOP(POC$_HEAPEXH)`** prints `%POC-F-HEAPEXH, heap exhausted:
  NEW cannot allocate the block` and VMS's traceback, and the program
  exits `%X1D0C805C`: fatal, though the message was declared an error.
  Hence `HEAPEXH /FATAL` (section 1).
- **After the program has exited**, DCL's `F$MESSAGE` of its status
  gives `%NONAME-E-NOMSG`: the program's message section went with it.
  With `POCMSG.OBJ` linked alone as a message image and loaded by `SET
  MESSAGE`, `F$MESSAGE` gives poc's text for trap 4 and trap 21, with
  or without bit 28; `SET MESSAGE/DELETE` takes it away again. Hence
  `POCMSG.EXE` and `SETUP.COM`'s `SET MESSAGE` (section 3).
- **The decoding** `($STATUS .AND. %X7FF8) / 8` gives 4 for trap 4 and
  261 for `HALT(5)`.
