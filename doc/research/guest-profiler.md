# A profiler for poc's programs on the VAX/VMS guest: an analysis

Written 2026-12-05, with poc 0.17.0. This is an analysis written to
decide whether to build a sampling profiler into poc's VAX runtime, and
how. It changes nothing in poc. The facts about VMS come from the 5.x
manuals that `doc/developer/vax-macro32-backend.md` section 22.1 cites.
Statements marked **to check** still need those manuals or a run on the
guest.

## 1. Why

`doc/developer/performance-comparisons.md` section 1 measured poc on the
SIMH MicroVAX 3900:

- poc compiles the 10,000-line benchmark in 98.96 CPU seconds, where DEC
  Ada takes 10.88.
- poc compiles a one-line "hello" in 3.63 s, where DEC Ada takes 0.11.
- poc's programs run 1.4 times slower than DEC Ada's and 2.1 times
  slower than VAX C's.

Those are totals. Nothing says where the time goes on the guest: in
calls, in memory traffic from keeping every variable in memory, in the
collector, in reading interfaces, or in starting the image. A profile
would rank the work that could speed poc up on the VAX (register
allocation, `JSB` linkage for internal procedures, addressing modes,
cheaper interface reading). It would also measure each change before
and after, and give poc's users on VMS a profiler for their own
programs.

Profiling a host poc that writes VAX objects (`perf` on atla) shows the
algorithmic hot spots, and it can be done today. It can't show the cost
of poc's VAX code itself, which `performance-comparisons.md` section 3
puts at about a factor of 2 on the guest.

## 2. The mechanism: what the manuals give

- **An AST routine receives the interrupted PC.** VMS calls an AST
  routine with `CALLG`. Its argument list has five longwords: the AST
  parameter, then R0, R1, the PC and the PSL "saved when the process was
  interrupted by delivery of the AST" (`AA-LA68B`, 5-3 to 5-4). A sampler
  reads argument 4 and doesn't need to walk any frame.
- **An AST routine is an ordinary Oberon procedure** to poc, which uses
  the standard calling convention throughout (`vax-macro32-backend.md`
  section 22.2).
- **`$SETIMR` with an AST** gives the clock. Its granularity is the
  system clock tick, 10 ms. A timer fires once, so the AST routine
  requests the next one. `VMSLIB`'s `Timers` already declares
  `$SETIMR` (section 22.6), but a profiler in `POCRTL` would declare
  its own, as `Tasks` does.
- **The exit handler** that poc's runtime already declares (`$DCLEXH`)
  can write the samples when the image ends, traps included.

## 3. Proposed design

### 3.1 Sampling

1. At start-up, if profiling is on, request a timer AST one tick ahead
   with a request ID of the profiler's own.
2. The AST routine adds the interrupted PC to a table, together with the
   CPU time used since the previous sample (section 4.1). It then
   requests the next timer and returns.
3. At exit, write the table to the profile file: the image name, the
   counts, and each PC with its weight.

The table is a fixed array allocated before sampling starts, never from
poc's heap, since the AST can arrive while the main line is between
heap operations. A hash of PCs is enough: a 100-second run at 10 ms is
10,000 samples, over far fewer distinct PCs.

### 3.2 Turning it on

The runtime checks a logical name at start-up, for example
`POC$PROFILE`, which names the output file. Then any image poc built can
be profiled without relinking, `POC.EXE` included:

```
$ DEFINE POC$PROFILE SYS$LOGIN:POC.PRF
$ POC -compile BENCH.MOD
$ DEASSIGN POC$PROFILE
```

A `Profiler` module with `Start`, `Stop` and `Write` would serve a
program that wants to profile one stretch of its run. A poc option
(`-profile`) would mean relinking whatever is measured, `POC.EXE`
itself included, so it is not the first choice.

### 3.3 Attribution, on the host

Turning PCs into procedures and lines is done on atla, not the guest:

- `LINK/MAP/FULL` gives each object module's program section base
  addresses in the image. It lists only global symbols, so it can't name
  poc's procedures by itself.
- poc already knows each routine's offset in its section and its line
  table. `VaxImage` notes both for the traceback and debugger records
  (`vax-dst-records.md`). They can come from the image's traceback
  records, or from a small side file per module written when the
  profiler is wanted.
- Base plus offset gives the procedure, and the line table gives the
  line.

A host tool, `tools/vax-profile`, fetches the profile file and the map
over FTP, in the way `tools/vax-run` fetches output. It prints the
weight by procedure, by module and by line.

### 3.4 Call graph, later

poc calls every procedure with `CALLS`, so the chain of saved FPs is
intact. Walking it from inside the AST routine would give inclusive
time per caller. **To check:** whether the AST's frame chains back into
the interrupted frames. The manuals leave this open, as they do the
condition-handler search from an AST (`vax-macro32-backend.md` section
22.1). One run on the guest settles it. A flat profile is enough to
start.

## 4. Traps for the unwary

### 4.1 The heap runs with ASTs disabled

Since Phase 17, `GarbageCollectedHeap` disables ASTs while it works
(`PLAN.md`, Phase 17; `vax-macro32-backend.md` section 22.5). A timer that expires during a
200 ms collection waits until the collection ends. It then arrives
once, so the collection gets one sample where it should get twenty. A
profile counting samples would show the collector as nearly free,
which is exactly wrong.

The remedy: weight each sample by the CPU time used since the previous
one, read with `$GETJPI` (`JPI$_CPUTIM`, in 10 ms units). The delayed
sample then lands just after the point where the heap re-enables
ASTs, with its full weight, and the host tool labels that PC
"collector". The same weighting covers system services, during which a
user-mode AST also waits (`AA-LA69B`, SYS-512).

### 4.2 Elapsed time or CPU time

A plain `$SETIMR` counts elapsed time, so page-fault and I/O waits
produce samples too. **To check** in `AA-LA69B`: whether 5.5's
`$SETIMR` takes a flag for a CPU-time timer. Without one, the weighting
of 4.1 still makes the totals CPU-correct, only sampled unevenly in
time.

### 4.3 Sharing the timer with `Tasks`

`Tasks` uses `$SETIMR` for its own waits and `$CANTIM` to withdraw them
(`doc/developer/tasks.md`, the idle step on VMS). The profiler's request ID must differ from
every one `Tasks` uses, so that a `$CANTIM` in `Tasks` doesn't cancel the
profiler. The profiler holds one AST against `ASTLM` at a time.
Coroutines don't matter to a flat profile, since a PC is a PC whatever
stack it runs on.

### 4.4 SIMH is not a CVAX

The profile shows where SIMH spends its time. For poc's code (plain
moves, compares, branches and `CALLS`) that is probably close to the
hardware's proportions. Microcoded or emulated instructions, string
instructions in particular, are where SIMH and a CVAX are most likely
to disagree. Prefer changes that do less work by any count.

### 4.5 Resolution

A 99-second compile gives about 10,000 samples: enough for procedures,
and for the hottest lines. A 3.6-second "hello" gives about 360, so run
it several times and merge the files.

## 5. Alternatives

| Alternative | Verdict |
|---|---|
| **Phase timings** on the guest: one `-verbose` line per phase (starting the image, reading interfaces, parsing, checking, encoding, writing), timed with `LIB$INIT_TIMER` and `LIB$SHOW_TIMER` | Do first. It takes an afternoon, and it says at once whether "hello"'s 3.6 s is the image's start or `Out`'s interfaces. |
| **`perf` on atla** of a host poc writing VAX objects | Do as well. Free, and exact for the algorithmic hot spots, though blind to VAX code quality. |
| **SIMH's instruction history** (`SET CPU HISTORY`) | No. It means typing into the SIMH console, the VAX's operator console, which is ruled out. |
| **DEC's Performance and Coverage Analyzer** | On the guest since 2026-12-06, but not on every VMS system poc is meant for. Use it where it exists, and to check this profiler (below). |
| **Instrumenting every procedure** (counting calls and time at entry and exit) | No. It changes the very costs being measured: `CALLS` overhead is one of the suspects. |

**PCA on the guest.** VAX PCA 3.0-8 was installed on the guest on
2026-12-06, and it works with poc's output. Compile with `-g`, then link
with the options file that poc's `<M>.COM` writes, but with
`LINK/DEBUG=SYS$LIBRARY:PCA$OBJ.OBJ` instead of `/DEBUG`. `RUN` then gives
the collector's prompt (`SET DATAFILE x.PCA`, `SET PC_SAMPLING`, `GO`),
and `PCA x` analyses the data (`PLOT PROGRAM_ADDRESS BY ROUTINE`,
`TABULATE PROGRAM_ADDRESS BY LINE`). Both run from a command file through
`tools/vax-do`. A test program that spends its time in one procedure gave
all 217 samples to that procedure and to the line of its loop, from poc's
`-g` records. Routine names appear mangled, and PCA notes
`%PCA-I-NOTORIGSRC`, as the debugger does. PCA does not make this
profiler unnecessary: a site that runs poc's programs may not have PCA,
since it is a separately licensed layered product, and the VMS system
poc is ultimately meant for cannot have it installed. PCA can
profile poc on the guest now, and it can cross-check this profiler: on
the same program, the two profilers' percentages by routine and by line
should roughly agree.

## 6. Size, tests and documentation

- **Runtime:** a `Profiler` module in `rtl/vax`, 300–500 lines of
  Oberon, in `POCRTL`, with the start-up check of `POC$PROFILE` in
  `Platform` or the program's start.
- **Host tool:** `tools/vax-profile`, about 200 lines.
- **Fixtures** (VAX only):
  - A program where one procedure does about three times another's work,
    checked for the ratio within a tolerance.
  - One that allocates heavily, checked for the collector's share being
    present (section 4.1).
  - One under `Tasks` with timers of its own, checked that both work
    (section 4.3).
- **Documentation:** a design section in `vax-macro32-backend.md`
  checked against the 5.5-2 manuals before any code, as for the earlier
  VMS work, and a section of the User's Guide's VMS chapter.

Effort: a few days, most of it the host tool and the checking against
the manuals.

## 7. What it would settle

- Where poc's 98.96 s and 3.63 s go on the guest, which ranks the VAX
  code improvements and the work on reading interfaces.
- A before-and-after figure for each such change, alongside the
  benchmark of `performance-comparisons.md`.
- A profiler poc's users can use on their own programs under VMS.
- For the Ada compiler sketched in `~/Repos/scratch/Language-Design`
  (`ada95.md`, Part II), the largest unknown: how fast the code a
  poc-built compiler runs as can be made.
