# Performance Comparisons, After

A follow-up to `performance-comparisons.md` (2026-12-05, poc 0.17.0). That
report found poc 9–25× slower to compile than DEC's compilers on the SIMH
VAX/VMS guest, with a fixed cost of 3.6 s for "hello". `PLAN.md`'s "Ongoing
implementation enhancements", item 21, then made poc faster; section 4
lists what changed. This report repeats every comparison of the first, and
adds one the first did not make, poc compiling its own 0.17.0 source;
all were measured on 2026-12-08, twice:

- with **poc 0.17.0**, the release the work started from: the RPM
  installed on atla (`poc 0.17.0 (5927bcaa)`) and the kit installed on the
  guest in `DUA1:[POC]` (section 1);
- with **poc from `main`** at `f2d9c448`, the last of item 21's changes
  merged (section 2). On atla this is poc built by poc, Stage 2 of the
  tree's bootstrap (`build/stage2/bin/poc`), as the RPM's is. On the
  guest it is `make vax-kit`'s base kit, unpacked and built by its own
  `@BUILD O2` in `[USERS.POC.PERFMAIN]`, as a site would install it. The
  version still says 0.17.0; it reads `f2d9c448-dirty` only because
  `PLAN.md` and `tools/compile-speed` had edits not yet committed.

Section 3 compares the two. **Every figure is the median of 3 runs**,
including the 2,500-line version, which the first report ran once. The
programs, tools and method are the first report's (its introduction and
`tools/compile-speed/README.md`). `vax-bench.sh` now takes
`VAX_BENCH_SETUP` (which poc), `VAX_BENCH_TAG` (the logs' names) and
`VAX_BENCH_FUNCTIONS` (the 2,500-line version). The logs and tables are
in `tools/compile-speed/results/`, named `*-2026-12-08*`.

On top of the two sets, which ran one after the other, both machines also
ran the two pocs alternating within one run (AB, BA, AB), so that a change
in the host's load falls on both alike: `atla-2026-12-08-interleaved-stage2.tsv`
and `vax-interleaved-2026-12-08.log`. Their figures agree with the sets'
to within a few percent (section 3.3).

**In short.** On the guest, main's poc compiles the 400-function program
in 16.4 s of CPU, where 0.17.0 takes 88.9 s (5.4× faster). It compiles
"hello" in 0.21 s, where 0.17.0 takes 3.30 s (16× faster), and its
program runs 4.5% faster. DEC Ada is now 1.5× faster than poc, not 9×.
poc compiling its own 0.17.0 source takes 99.9 s of CPU there, where
0.17.0 takes 772.9 s (7.7× faster). On atla poc's own work is 13%
faster, `-opt 0` compiles 6–12% faster, and its `-opt 2` program runs 14%
faster; poc compiling itself takes the same time at `-opt 2` and 3% less
at `-opt 0`. But **`-opt 2` compiles of this program got 10× slower**, 1.9 s
to 19 s: candidate I's internal linkage lets LLVM inline all 400
functions into the module body, where one of its passes then takes most
of the time. This was `PLAN.md` bug 45, since fixed: the `-opt 2`
compile now takes 2.4 s (section 3.2).

## 1. poc 0.17.0

### 1.1 The guest: compile time

On the SIMH MicroVAX 3900 (VMS 5.5-2H4), the compile alone (poc
`-compile`, no link), CPU from the subprocess's `F$GETJPI`:

| Compiler | Lines | CPU s | poc is | Page faults | Peak virtual (pages) |
|---|---|---|---|---|---|
| **poc** 0.17.0 (`-compile`) | 10,011 | **88.94** | — | 62,447 | 29,735 |
| DEC Ada (default `/OPTIMIZE`) | 10,010 | 9.86 | 9.0× slower | 29,431 | 27,355 |
| DEC Ada `/NOOPTIMIZE` | 10,010 | 8.43 | 10.6× slower | 28,423 | 27,244 |
| VAX C (default `/OPTIMIZE`) | 10,412 | 7.50 | 11.9× slower | 89,481 | 24,695 |
| VAX C `/NOOPTIMIZE` | 10,412 | 5.13 | 17.3× slower | 47,746 | 16,354 |
| VAX BASIC | 12,805 | 4.80 | 18.5× slower | 3,287 | 9,543 |
| VAX FORTRAN | 12,807 | 4.16 | 21.4× slower | 936 | 5,682 |
| VAX FORTRAN `/NOOPTIMIZE` | 12,807 | 3.33 | 26.7× slower | 947 | 5,682 |

**Fixed cost.** "hello" takes poc 3.30 s (peak 7,783 pages), DEC Ada
0.15 s, and C, FORTRAN and BASIC 0.00–0.02 s.

**The 2,500-line version** (100 functions): poc 23.46 s, DEC Ada 2.47 s
(`/NOOPTIMIZE` 2.07), VAX C 1.69 s (1.27), BASIC 1.20 s, FORTRAN 0.87 s
(0.89).

**Rates.** Leaving out the fixed cost, poc compiles about 117 lines per CPU
second. DEC Ada manages about 1,030, VAX C 1,400–2,000 and FORTRAN about
3,100.

Every figure is about 10% below the first report's (poc 98.96 s, DEC Ada
10.88 s), DEC's compilers' as much as poc's: the guest's host, atla, was
quieter. The ratios are the first report's within a few percent.

### 1.2 The guest: running the programs

`VAXRUN.COM`, the 400 functions called 1,000 times, each image run 3
times, the images in turn. Every image printed 681074:

| Compiler | Run CPU s | × FORTRAN | Image (blocks) |
|---|---|---|---|
| VAX FORTRAN | 16.15 | 1.0 | 269 |
| VAX C | 17.68 | 1.1 | 235 |
| VAX FORTRAN `/NOOPTIMIZE` | 19.04 | 1.2 | 301 |
| VAX C `/NOOPTIMIZE` | 24.14 | 1.5 | 303 |
| DEC Ada `/NOCHECK` | 24.60 | 1.5 | 346 |
| DEC Ada | 27.26 | 1.7 | 379 |
| **poc** 0.17.0 | **36.69** | **2.3** | 617 |
| DEC Ada `/NOOPTIMIZE` | 38.85 | 2.4 | 515 |
| VAX BASIC | 66.38 | 4.1 | 553 |

`VERIFY.COM` built and ran the 400-function program with poc, VAX C,
FORTRAN and BASIC; each printed 113054.

### 1.3 atla: compile time

On atla (Fedora 44, Intel Core i9-13900HX), `host-bench.py --cpu 6`:
every command pinned to one performance core, the compile to an object
file only, each run in a fresh directory. CPU is user plus system time.
The lines-per-second rate leaves out the "hello" cost.

| Compiler | Lines | hello CPU s | CPU s | Peak RSS MB | Lines per CPU s |
|---|---|---|---|---|---|
| poc `-opt 0` | 10,011 | 0.01 | 0.32 | 94 | 32,300 |
| poc `-opt 2` (default) | 10,011 | 0.01 | 1.94 | 112 | 5,190 |
| gcc `-O0` | 10,412 | 0.00 | 0.35 | 74 | 29,700 |
| gcc `-O2` | 10,412 | 0.00 | 3.19 | 147 | 3,260 |
| clang `-O0` | 10,412 | 0.00 | 0.04 | 89 | 260,000 |
| clang `-O2` | 10,412 | 0.00 | 2.05 | 126 | 5,080 |
| g++ `-O0` | 10,412 | 0.14 | 0.52 | 135 | 27,400 |
| g++ `-O2` | 10,412 | 0.14 | 3.41 | 209 | 3,180 |
| clang++ `-O0` | 10,412 | 0.09 | 0.13 | 110 | 260,000 |
| clang++ `-O2` | 10,412 | 0.09 | 4.26 | 135 | 2,500 |
| GNAT `-O0` | 10,010 | 0.01 | 0.68 | 133 | 14,900 |
| GNAT `-O2` | 10,010 | 0.01 | 4.04 | 219 | 2,480 |
| GNAT `-O2 -gnatp` | 10,010 | 0.01 | 3.66 | 225 | 2,740 |
| gm2 `-O0` | 10,012 | 0.00 | 3.08 | 249 | 3,250 |
| gm2 `-O2` | 10,012 | 0.00 | 6.19 | 449 | 1,620 |
| gfortran `-O0` | 12,807 | 0.00 | 0.50 | 95 | 25,600 |
| gfortran `-O2` | 12,807 | 0.00 | 3.49 | 180 | 3,670 |
| lfortran | 12,807 | 0.00 | 1.54 | 100 | 8,320 |
| lfortran `--fast` | 12,807 | 0.00 | 3.79 | 129 | 3,380 |

poc's own work (`-emit-llvm-ir`, from the interleaved run) is 0.15 s,
about 67,000 lines per second.

### 1.4 atla: running the programs

The 400 functions called 50,000 times. All 19 programs printed 701074.

| Compiler | Run CPU s | × gcc `-O2` |
|---|---|---|
| g++ `-O2` | 2.90 | 1.0 |
| gcc `-O2` | 2.97 | 1.0 |
| GNAT `-O2 -gnatp` | 3.02 | 1.0 |
| gfortran `-O2` | 3.02 | 1.0 |
| GNAT `-O2` | 3.25 | 1.1 |
| gm2 `-O2` | 3.48 | 1.2 |
| clang++ `-O2` | 4.11 | 1.4 |
| clang `-O2` | 4.23 | 1.4 |
| lfortran `--fast` | 4.68 | 1.6 |
| **poc `-opt 2`** (default) | **5.55** | **1.9** |
| gcc `-O0` | 6.61 | 2.2 |
| g++ `-O0` | 6.63 | 2.2 |
| gfortran `-O0` | 6.98 | 2.4 |
| gm2 `-O0` | 7.55 | 2.5 |
| clang++ `-O0` | 11.13 | 3.7 |
| clang `-O0` | 11.19 | 3.8 |
| GNAT `-O0` | 12.30 | 4.1 |
| lfortran | 12.52 | 4.2 |
| **poc `-opt 0`** | **22.36** | **7.5** |

These run 20–30% faster than the first report's (poc's `-opt 2` 8.08 s
then, gfortran's `-O2` 4.40 s), all compilers alike: atla was busier on
2026-12-05 (that report's caveat in section 2.4).

### 1.5 Compiling poc itself

The first report did not time this. Here each poc compiles the source of
poc 0.17.0 (from its tarball and kit) as a release's own build does: the
whole program, the runtime from source too (`-clear-library-path`),
under `-OC`. On the guest that is the kit's `BUILDVIAOBJ.COM` step,
`POC @FULL.ARGS` in a fresh directory, writing 44 objects and
`POC.COM`. On atla it is `tools/bootstrap/stage2`'s command, `poc -OC
-clear-library-path -import-path ... -o poc -build src/driver/Poc.Mod`,
pinned to CPU 6, at `-opt 2` (the default, as the RPM is built) and at
`-opt 0`; every poc it built printed `poc 0.17.0 (5927bcaa)`. The two
pocs alternated, A B B A A B on the guest and AB BA AB on atla
(`vax-self-compile-2026-12-08.log`, `atla-2026-12-08-self.tsv`); this
section has 0.17.0's medians, section 2.5 main's.

| poc 0.17.0 compiling itself | CPU s | Elapsed s | Peak memory | Page faults |
|---|---|---|---|---|
| Guest | 772.9 | 779 | 31,888 pages virtual, 26,475 working set | 53,226 |
| atla `-opt 2` | 25.53 | 25.62 | 248 MB RSS | |
| atla `-opt 0` | 4.86 | 4.88 | 117 MB RSS | |

## 2. poc from main

The same comparisons, run right after section 1's. DEC's and the Linux
compilers' figures are repeated, not reused, so each set stands alone.

### 2.1 The guest: compile time

| Compiler | Lines | CPU s | poc is | Page faults | Peak virtual (pages) |
|---|---|---|---|---|---|
| **poc** main (`-compile`) | 10,011 | **16.36** | — | 134,433 | 24,051 |
| DEC Ada (default `/OPTIMIZE`) | 10,010 | 10.87 | 1.5× slower | 27,848 | 27,355 |
| DEC Ada `/NOOPTIMIZE` | 10,010 | 8.29 | 2.0× slower | 28,689 | 27,244 |
| VAX C (default `/OPTIMIZE`) | 10,412 | 7.59 | 2.2× slower | 84,654 | 24,695 |
| VAX C `/NOOPTIMIZE` | 10,412 | 5.12 | 3.2× slower | 46,973 | 16,354 |
| VAX BASIC | 12,805 | 4.78 | 3.4× slower | 3,299 | 9,543 |
| VAX FORTRAN | 12,807 | 4.16 | 3.9× slower | 946 | 5,682 |
| VAX FORTRAN `/NOOPTIMIZE` | 12,807 | 3.34 | 4.9× slower | 951 | 5,682 |

**Fixed cost.** "hello" takes poc 0.21 s (peak 8,860 pages), DEC Ada
0.04 s, and C, FORTRAN and BASIC 0.01–0.03 s.

**The 2,500-line version**: poc 4.23 s, DEC Ada 3.32 s (`/NOOPTIMIZE`
2.27), VAX C 2.05 s (1.28), BASIC 1.27 s, FORTRAN 0.99 s (0.94). DEC's
figures here are 5–35% above section 1.1's, Ada's most, for the same
compilers on the same files: on runs of 1–3 s the guest's spread is that
large. That makes the 2,500-line ratios rough; the 400-function ones are
steadier.

**Rates.** Leaving out the fixed cost, poc compiles about 620 lines per
CPU second, against 117 for 0.17.0. DEC Ada (1,030) is now 1.7× faster
per line, not 9×.

### 2.2 The guest: running the programs

Every image printed 681074, and `VERIFY.COM`'s four programs 113054.

| Compiler | Run CPU s | × FORTRAN | Image (blocks) |
|---|---|---|---|
| VAX FORTRAN | 16.15 | 1.0 | 269 |
| VAX C | 17.69 | 1.1 | 235 |
| VAX FORTRAN `/NOOPTIMIZE` | 19.03 | 1.2 | 301 |
| VAX C `/NOOPTIMIZE` | 24.10 | 1.5 | 303 |
| DEC Ada `/NOCHECK` | 24.59 | 1.5 | 346 |
| DEC Ada | 27.24 | 1.7 | 379 |
| **poc** main | **35.04** | **2.2** | 574 |
| DEC Ada `/NOOPTIMIZE` | 38.82 | 2.4 | 515 |
| VAX BASIC | 66.33 | 4.1 | 553 |

### 2.3 atla: compile time

| Compiler | Lines | hello CPU s | CPU s | Peak RSS MB | Lines per CPU s |
|---|---|---|---|---|---|
| poc `-opt 0` | 10,011 | 0.01 | 0.30 | 93 | 34,500 |
| poc `-opt 2` (default) | 10,011 | 0.01 | **19.70** | 130 | **510** |
| gcc `-O0` | 10,412 | 0.00 | 0.35 | 74 | 29,700 |
| gcc `-O2` | 10,412 | 0.00 | 3.25 | 147 | 3,200 |
| clang `-O0` | 10,412 | 0.00 | 0.05 | 90 | 208,000 |
| clang `-O2` | 10,412 | 0.00 | 2.05 | 126 | 5,080 |
| g++ `-O0` | 10,412 | 0.14 | 0.52 | 135 | 27,400 |
| g++ `-O2` | 10,412 | 0.14 | 3.39 | 209 | 3,200 |
| clang++ `-O0` | 10,412 | 0.09 | 0.13 | 110 | 260,000 |
| clang++ `-O2` | 10,412 | 0.09 | 4.27 | 135 | 2,490 |
| GNAT `-O0` | 10,010 | 0.01 | 0.67 | 133 | 15,200 |
| GNAT `-O2` | 10,010 | 0.01 | 4.04 | 220 | 2,480 |
| GNAT `-O2 -gnatp` | 10,010 | 0.01 | 3.63 | 225 | 2,770 |
| gm2 `-O0` | 10,012 | 0.00 | 3.05 | 249 | 3,280 |
| gm2 `-O2` | 10,012 | 0.00 | 6.19 | 450 | 1,620 |
| gfortran `-O0` | 12,807 | 0.00 | 0.50 | 95 | 25,600 |
| gfortran `-O2` | 12,807 | 0.00 | 3.41 | 180 | 3,760 |
| lfortran | 12,807 | 0.00 | 1.54 | 100 | 8,320 |
| lfortran `--fast` | 12,807 | 0.00 | 3.79 | 129 | 3,380 |

poc's own work (`-emit-llvm-ir`, from the interleaved run) is 0.13 s,
about 77,000 lines per second. The `-opt 2` figure is bug 45 (section
3.2). poc's rows were measured after the rest of the set
(`atla-2026-12-08-main-stage2.md`); the others are
`atla-2026-12-08-main.md`'s, whose own poc rows are the voc-built poc's
(section 5).

### 2.4 atla: running the programs

All 19 programs printed 701074.

| Compiler | Run CPU s | × gcc `-O2` |
|---|---|---|
| g++ `-O2` | 2.89 | 1.0 |
| gcc `-O2` | 3.00 | 1.0 |
| GNAT `-O2 -gnatp` | 3.00 | 1.0 |
| gfortran `-O2` | 3.02 | 1.0 |
| GNAT `-O2` | 3.23 | 1.1 |
| gm2 `-O2` | 3.49 | 1.2 |
| clang++ `-O2` | 4.08 | 1.4 |
| clang `-O2` | 4.11 | 1.4 |
| lfortran `--fast` | 4.69 | 1.6 |
| **poc `-opt 2`** (default) | **4.78** | **1.6** |
| gcc `-O0` | 6.56 | 2.2 |
| g++ `-O0` | 6.58 | 2.2 |
| gfortran `-O0` | 6.96 | 2.3 |
| gm2 `-O0` | 7.55 | 2.5 |
| clang++ `-O0` | 11.10 | 3.7 |
| clang `-O0` | 11.46 | 3.8 |
| GNAT `-O0` | 12.30 | 4.1 |
| lfortran | 12.44 | 4.1 |
| **poc `-opt 0`** | **22.47** | **7.5** |

### 2.5 Compiling poc itself

The same compile of 0.17.0's source, by main's poc, interleaved with
section 1.5's:

| poc from main compiling itself | CPU s | Elapsed s | Peak memory | Page faults |
|---|---|---|---|---|
| Guest | 99.9 | 106 | 29,074 pages virtual, 24,050 working set | 64,092 |
| atla `-opt 2` | 25.60 | 25.70 | 244 MB RSS | |
| atla `-opt 0` | 4.70 | 4.73 | 117 MB RSS | |

Each of main's three runs on the guest wrote the same 44 objects and
`POC.COM` as 0.17.0's.

## 3. 0.17.0 against main

### 3.1 The guest

| | 0.17.0 | main | Change |
|---|---|---|---|
| Compile, 400 functions (CPU s) | 88.94 | 16.36 | **5.4× faster** (-82%) |
| Compile, 100 functions (CPU s) | 23.46 | 4.23 | 5.5× faster (-82%) |
| Compile, "hello" (CPU s) | 3.30 | 0.21 | **16× faster** (-94%) |
| Lines per CPU s, fixed cost left out | 117 | 620 | 5.3× |
| Peak virtual, 400 functions (pages) | 29,735 | 24,051 | -19% |
| Peak working set, 400 functions (pages) | 22,885 | 13,618 | -40% |
| Page faults, 400 functions | 62,447 | 134,433 | 2.2× |
| Peak virtual, "hello" (pages) | 7,783 | 8,860 | +14% |
| Run, 400 functions × 1,000 (CPU s) | 36.69 | 35.04 | -4.5% |
| Run, × VAX FORTRAN | 2.3 | 2.2 | |
| Image (blocks) | 617 | 574 | -7% |
| poc's compile against DEC Ada's | 9.0× slower | 1.5× slower | |
| poc's compile against VAX FORTRAN's | 21× slower | 3.9× slower | |
| **poc compiling itself (CPU s)** | **772.9** | **99.9** | **7.7× faster** (-87%) |
| poc compiling itself, elapsed | 13 min 0 s | 1 min 46 s | |
| poc compiling itself, peak virtual (pages) | 31,888 | 29,074 | -9% |
| poc compiling itself, page faults | 53,226 | 64,092 | +20% |

1. **The fixed cost is gone.** "hello" went from 3.3 s to 0.2 s, about
   DEC Ada's 0.15 s of the first set. The first report called this
   what users feel most. Most of it came from reading each interface once
   (changes 1 and 4), from hashing in `INTEGER`s rather than `LONGINT`s,
   whose multiplication is a call on the VAX (7 and 8), and from
   `DIVMOD`'s single `DIVL3` (9).
2. **The 400-function compile is 5.4× faster**: the module is parsed
   and checked once, not three times (3); lookups are hashed (2); and
   poc's own VAX code is better (9–12), as is its collector (13–15).
   poc is now 1.5–2× slower than DEC Ada and 2–5× slower than VAX C,
   FORTRAN and BASIC, not 9–27×.
3. **Memory.** Peak virtual memory fell 19% and the peak working set
   40% (5 and 6), even though F grows the heap to twice the live data
   (15). Page faults more than doubled: F's larger, sparser heap is
   touched in more places. Elapsed time stayed within 4% of CPU time
   (17.00 s against 16.36), so on this guest the faults are cheap soft
   faults.
4. **poc's programs gained a little** (4.5%, image 7% smaller), from the
   better VAX code (9–12). Of this program's divisors only 2 is a power
   of two, and it tests no `IN` or `ODD`.
   They run 2.2× slower than VAX FORTRAN's and 2.0× slower than VAX C's;
   variables still live in memory (first report, section 1.2). poc's
   program is now 10% faster than DEC Ada's `/NOOPTIMIZE` one, not 2%.
5. **poc builds itself 7.7× faster**, 13 minutes to under 2: after
   "hello", the largest gain here. Real code imports far more than the
   generated program: each of poc's 44 modules imports several others,
   and 0.17.0 read and checked each interface again for every module
   that imports it (changes 1 and 4), hashing every key in `LONGINT`
   calls (7 and 8). Peak memory is 9% lower, with 20% more page faults,
   as for the 400-function program.

### 3.2 atla

| | 0.17.0 | main | Change |
|---|---|---|---|
| poc's own work, `-emit-llvm-ir` (CPU s) | 0.15 | 0.13 | -13% |
| Compile `-opt 0` (CPU s) | 0.32 | 0.30 | -6% |
| Compile `-opt 2` (CPU s) | 1.94 | **19.70** | **10× slower (bug 45)** |
| Compile "hello" (CPU s) | 0.01 | 0.01 | |
| Peak RSS `-opt 2` (MB) | 112 | 130 | +16% |
| Run `-opt 0` (CPU s) | 22.36 | 22.47 | same |
| Run `-opt 2` (CPU s) | 5.55 | 4.78 | **-14%** |
| Run `-opt 2`, × gcc `-O2` | 1.9 | 1.6 | |
| Run `-opt 2`, × clang `-O2` | 1.3 | 1.2 | |
| poc compiling itself, `-opt 2` (CPU s) | 25.53 | 25.60 | same |
| poc compiling itself, `-opt 0` (CPU s) | 4.86 | 4.70 | -3% |
| poc compiling itself, peak RSS `-opt 2` (MB) | 248 | 244 | -2% |

1. **poc's own work is 13% faster** (changes 1–4, 7, 8), and the
   `-opt 2` program 14% faster: with internal linkage (16) LLVM inlines
   and specializes the private procedures. The first report put the
   external linkage at about 1.3× of poc's gap to clang; the gap is
   now 1.2×, the rest the index checks and floored `DIV`/`MOD`.
2. **`-opt 2` compiles of this program are 10× slower: bug 45.** The IR
   poc writes differs only in `internal`, but clang now takes 19 s on it.
   With every function internal, LLVM inlines all 400 into the module
   body, which calls each with a constant, and `IndVarSimplifyPass`
   takes 16 of the 19 s on that one function (`clang -ftime-report`).
   The same program in C, its functions `static`, is inlined the same
   way and compiles in 2 s, with `-fwrapv` too. Editing the IR showed
   that poc's floored `DIV`/`MOD` sequence (`sdiv`, `srem`, a sign test
   and two `select`s) is what makes that pass slow: made truncating, the
   compile takes 4.5 s. The time grows faster than the program (0.28,
   0.75, 2.83 and 19.6 s for 50, 100, 200 and 400 functions), so a module
   body calling many small private procedures is the case to fix. poc
   compiling itself, whose module bodies call little, got no slower
   (section 2.5: 25.60 s against 25.53). `PLAN.md` has the details.
   Fixed after these measurements (`e9be0761`, 2026-12-08): a call in a
   module body outside any loop, which runs once, is marked `noinline`,
   and the `-opt 2` compile takes 2.4 s of CPU while the program still
   runs in 5.0 s.
3. **`-opt 0` compiles are 6–12% faster** (0.33 against 0.29 s
   interleaved), poc's own part being faster and clang `-O0` taking the
   same 0.11 s on either IR. A first measurement of main used the tree's
   `build/bin/poc`, which is Stage 0, built by voc through gcc: it showed
   `-opt 0` 0.04–0.06 s *slower* and `-emit-llvm-ir` 0.11 s. Built by
   poc, as a release is, main is faster at both; the voc-built poc does
   the front end's work faster and the rest more slowly.
4. **poc compiling itself on atla gains little**: at `-opt 2` clang's
   optimizer takes nearly all of the 25 s, at `-opt 0` clang still the
   larger part, and poc's own share was already small there.

### 3.3 The interleaved runs

The two pocs alternating in one run, on each machine (medians of 3):

| | 0.17.0 | main |
|---|---|---|
| Guest: compile "hello" | 3.38 | 0.13 |
| Guest: compile 100 functions | 22.52 | 4.02 |
| Guest: compile 400 functions | 88.72 | 16.26 |
| Guest: run × 1,000 | 36.68 | 35.02 |
| atla: `-emit-llvm-ir` | 0.15 | 0.13 |
| atla: compile `-opt 0` | 0.33 | 0.29 |
| atla: compile `-opt 2` | 1.97 | 19.33 |
| atla: run `-opt 0` | 22.54 | 22.61 |
| atla: run `-opt 2` | 5.73 | 4.95 |

They agree with sections 1 and 2. Sections 1.5 and 2.5 were interleaved
runs themselves. The guest's "hello" is 0.13 s
here against 0.21 s there, but runs that short are within the guest's
spread.

### 3.4 Both machines

| | atla | guest | guest ÷ atla |
|---|---|---|---|
| One repetition, C at `-O2` / VAX C | 0.059 ms (gcc) | 17.7 ms | 300× |
| One repetition, poc 0.17.0's program | 0.111 ms | 36.7 ms | 330× |
| One repetition, main's program | 0.096 ms | 35.0 ms | 370× |
| poc 0.17.0 compiling, its own work | 0.15 s | 88.94 s | 590× |
| main compiling, its own work | 0.13 s | 16.36 s | 130× |

The first report found poc compiling 580× slower on the guest, against
a machine ratio of about 300×, and put most of the difference on poc's
VAX code. With main it is 130×, now below the machine ratio. On atla
LLVM's code and the C library's `malloc` were never slow, so the
VAX-only changes (5, 6 and 9–15) and changes whose saving is much larger
on the VAX (7: a `LONGINT` multiplication is a call there) gained nothing
or little there. The reading changes (1–4) gained on both.

## 4. What changed between 0.17.0 and main

`PLAN.md`'s "Ongoing implementation enhancements", item 21 (closed
2026-12-08; its record is in `doc/history/ongoing-work.md`), has the full
account of each change, with its measurements at the time. In the order
they were made (2026-12-05 to 2026-12-08):

Reading less, on both back ends:

1. **Each imported interface read once per run.** `SemanticActions` keeps
   each library interface it has read and checked, and
   `Libraries.ReadOwner` each `.owner` file, for the rest of the run.
   Compiling hello opens 97 files, not 191.
2. **Hashed scopes.** A scope of more than 16 names hashes them
   (`SymbolTable`), and `VaxEncoder`'s label table grows as it fills.
   Before, each lookup searched a list, and the time grew with uses ×
   declarations.
3. **A module named on the command line is parsed and checked once.**
   `Poc.ReadMembers` parses only a source's header to learn its name,
   and the module last checked is kept for writing (bug 44). The
   400-function program was parsed and checked three times.
4. **The run-wide interface cache.** Every interface checked without an
   error is kept for the whole run, `.sym` files of the program's own
   modules included. It is reused while the `.sym` a lookup would open
   has the same path and key. poc's own Stage 0 build reads 46 `.sym`
   files instead of 1,051.

Less memory in the VAX back end:

5. **Less live data while generating code.** Debugger descriptions are
   made only under `-g`. Each procedure's body is dropped once it is
   generated, and a module's tree once its files are written
   (`VaxCodeGenerator.ReleaseModule`).
6. **Smaller records.** A real numeral's text is a pointer, NIL in every
   other value, not a 256-byte array in each `Types.Value`. The same
   goes for a 33-byte one in each `VaxCodeGenerator.Operand`.

Hashing less, on both back ends:

7. **FNV-1a-64 on 16-bit limbs.** The hash of `.sym` keys and of VAX
   mangled names works on four 16-bit limbs in `INTEGER`s, not eight
   bytes in `LONGINT`s. Under `-OC` on the VAX each `LONGINT`
   multiplication was a call. Every key and name is unchanged.
8. **Hash caches.** The key of a `.sym` path, and each mangled VAX
   symbol, is computed once a run.

Better VAX code, so every program poc builds for VAX/VMS gains too, and
poc itself on the guest:

9. **Quadword `DIV` and `MOD` by a constant power of two in line**
   (`ASHQ`, `BICL3`). `PocRtl`'s `DIVMOD` divides two longwords with one
   `DIVL3` rather than a 64-step loop. Before, `DIVMOD` took 47% of the
   400-function compile's samples in DEC's PCA.
10. **C: longword `DIV` and `MOD` by a constant power of two in line**
    (`ASHL`, `BICL3`), in place of `DIVL3` with a floor fix-up.
11. **G: conditions branch directly.** `IN`, `ODD`, `IS` and the
    `HUGEINT`/`CARD64` relations as conditions branch on the bit or the
    condition codes. Before, each made a `BOOLEAN` in `R0` and then
    tested it.
12. **H: a local surely assigned before it is read is not cleared on
    entry.** A definite-assignment pass decides this, for up to 32
    scalar locals of a procedure.

The VAX collector (`rtl/vax/GarbageCollectedHeap.Mod`):

13. **A, B and D.** The hot paths read and write memory in line and test
    header flags as `SET` bits (A). A new block over 64 bytes is cleared
    by one `MOVC5` (B). A `SET` of the non-empty size classes lets
    allocation skip the empty ones (D).
14. **E: `ChunkOf` tries the chunk it found last first.**
15. **F: the block area grows to twice the live data, not 1.5 times**, as
    `rtl/llvm`'s already did. This trades memory for time.

The LLVM back end:

16. **I: what a module does not export gets `internal` linkage**, so
    LLVM may inline a private procedure and drop it. At `-opt 2` poc's
    own text is 7.9% smaller and runs 1.3% fewer instructions, and this
    report's program runs 16% faster. It also brought on bug 45
    (section 3.2).

## 5. Caveats

- Each set ran once, one after the other, over about 50 minutes on the
  guest and 20 on atla; the self-compiles took 45 minutes on the guest
  and 3 on atla. The interleaved runs (section 3.3) are the check
  that a change in load did not make the difference.
- atla runs the VMs and the SIMH guest, so its load varies from day to
  day: this report's seconds are 10–30% below the first report's for
  every compiler. Compare seconds only within one report; the ratios
  carry over.
- On the guest, runs of a second or two (the 2,500-line version's DEC
  compilers, "hello") vary by up to a third between sets.
- The programs are generated and uniform. Bug 45 shows how one change
  can help one shape of program and hurt another. poc compiling itself
  (sections 1.5 and 2.5) is the better measure on real code. Item 21's
  records timed a different self-compile, V1 building poc from
  `[.BOOTSTRAP.V1]`'s sources (about 223 s of CPU with change 7, 100.6
  s with F); this report's builds 0.17.0's kit as a site would.
- main's poc on atla was first measured as the tree's `build/bin/poc`,
  the voc-built Stage 0, by mistake: `atla-2026-12-08-main.md` and
  `atla-2026-12-08-interleaved.tsv` have its poc rows. A release's poc
  is built by poc, so this report uses Stage 2's
  (`atla-2026-12-08-main-stage2.md`, `-interleaved-stage2.tsv`). Stage
  0 was faster at the front end's work (0.10–0.11 s against 0.13) and
  slower at the rest (`-opt 0` 0.37 s against 0.29).
