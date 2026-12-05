# Performance Comparisons

How long poc takes to compile a program, and how fast the program it
builds runs, against other compilers on the same machine: DEC's on the
SIMH VAX/VMS guest (section 1), and GCC, Clang and other LLVM-based
compilers on atla (section 2). Measured 2026-12-05 with poc 0.17.0.

The tools that generate the programs and take the measurements are kept
outside this repository, in `~/Repos/scratch/Language-Design/compile-speed`
(its `README.md` says how to run them):

- `gen.py N OUTDIR [REPS]` writes the program in Oberon-2, C, C++,
  FORTRAN, VAX BASIC, Ada 83 and Modula-2.
- `vax-bench.sh compile|verify|run` runs the DCL procedures on the guest
  through `tools/vax-do`, and `vax-summary.py` tabulates their logs.
- `host-bench.py` does both comparisons on a Unix host.
- `results/` holds every log.

The same program in every language: a shared array of 100 integers and
400 functions, each a loop with an `IF`/`ELSIF`, array reads and writes,
a `WHILE` loop and a call of the previous function with its argument
halved, and a main program that calls them all and prints a running
total. That is about 10,000 lines in Oberon, C, C++, Ada and Modula-2,
and 12,800 in FORTRAN and BASIC. Every built program prints the same
total, 113054. For the run-time measurements the main program's calls
are wrapped in a loop of REPS repetitions, the only difference; every
build of that program also prints one total.

The programs are generated and uniform: they measure throughput on
simple code, not on real programs with many types, generics or imports.

## 1. Measured: poc against DEC's compilers on the guest

On the SIMH MicroVAX 3900 (VMS 5.5-2H4, 256 MB), poc 0.17.0 against
DEC's VAX C, VAX FORTRAN, VAX BASIC and DEC Ada (`ADA.EXE` of
1994-01-07).

### 1.1 Compile time

Each figure is the median of 3 runs of the compile alone (poc
`-compile`, no link), taken from the subprocess's `F$GETJPI`:

| Compiler | Lines | CPU s | poc is | Page faults | Peak virtual (pages) |
|---|---|---|---|---|---|
| **poc** 0.17.0 (`-compile`) | 10,011 | **98.96** | — | ~62k | 29,735 |
| DEC Ada (default `/OPTIMIZE`) | 10,010 | 10.88 | 9.1× slower | ~28k | 27,355 |
| DEC Ada `/NOOPTIMIZE` | 10,010 | 9.11 | 10.9× slower | ~28k | 27,244 |
| VAX C (default `/OPTIMIZE`) | 10,412 | 8.45 | 11.7× slower | ~75k | 24,695 |
| VAX C `/NOOPTIMIZE` | 10,412 | 5.68 | 17.4× slower | ~45k | 16,354 |
| VAX BASIC | 12,805 | 5.46 | 18.1× slower | ~3.6k | 9,543 |
| VAX FORTRAN | 12,807 | 4.68 | 21.1× slower | 930 | 5,682 |
| VAX FORTRAN `/NOOPTIMIZE` | 12,807 | 3.94 | 25.1× slower | 940 | 5,682 |

A page is 512 bytes, so poc's peak is about 15 MB and DEC Ada's about
14 MB. The subprocess alone peaks at about 5,000 pages.

**Fixed cost.** A one-line "hello" program takes poc 3.63 s of CPU
(peak 7,783 pages), DEC Ada 0.11 s (0.16 s with `/NOOPTIMIZE`), and C,
FORTRAN and BASIC 0.00–0.06 s. poc's comes mostly from reading `Out`'s
interface and what it imports, and from starting the compiler itself.

**Scaling.** A 2,500-line version (one run each) scales the same way:
poc 26.0 s, VAX C 2.1 s, BASIC 1.5 s, FORTRAN 1.2 s.

**Rates.** Leaving out the fixed cost, poc compiles about 105 lines per
CPU second here. DEC Ada manages about 920, VAX C 1,200–1,800 and
FORTRAN about 2,700. The 57 lines per second of poc compiling itself
(`vms-memory-results.md`) is lower because poc's own modules are larger
and more varied than these uniform functions, and each reads more
interfaces.

### 1.2 Running the programs

`VAXRUN.COM` builds the program, its 400 functions called 1,000 times
over, with every compiler and option, then runs each image 3 times, the
images in turn, so that a change in the host's load falls on all alike.
Every image printed the same total, 681074. Medians of 3:

| Compiler | Run CPU s | × FORTRAN | Image (blocks) |
|---|---|---|---|
| VAX FORTRAN | 18.62 | 1.0 | 269 |
| VAX C | 20.65 | 1.1 | 235 |
| VAX FORTRAN `/NOOPTIMIZE` | 22.14 | 1.2 | 301 |
| DEC Ada `/NOCHECK` | 27.71 | 1.5 | 346 |
| VAX C `/NOOPTIMIZE` | 27.84 | 1.5 | 303 |
| DEC Ada | 30.67 | 1.6 | 379 |
| **poc** 0.17.0 | **42.93** | **2.3** | 617 |
| DEC Ada `/NOOPTIMIZE` | 43.76 | 2.4 | 515 |
| VAX BASIC | 75.83 | 4.1 | 553 |

Elapsed time equalled CPU time within 0.02 s, with 45–150 page faults
and under 5,000 pages of virtual memory each. Building all nine images
took about 3 minutes, most of it poc's compile; the 27 runs took 15.

poc's program runs 2.1× slower than VAX C's and 1.4× slower than DEC
Ada's with its checks on, about as fast as DEC Ada's unoptimized, and
much faster than BASIC's. DEC Ada's checks cost it 11% (`/NOCHECK`),
where poc's are always on. poc's image is the largest. Its code is
straightforward: `VaxCodeGenerator` keeps every variable in memory and
uses R0-R5 only for the values of one expression, where DEC's optimizers
keep variables in registers across statements.

### 1.3 What it shows

1. **The gap is in poc, not in the languages.** DEC Ada is the slowest
   and largest of DEC's four compilers, a little slower than VAX C and
   about as big in memory as poc, and still 9× faster than poc. On
   atla poc's own work on the same program takes 0.17 s, where clang
   at `-O2` takes 2 s (section 2.3): poc is not slow by design. On the
   guest it runs as poc's own VAX code, which runs about 2× slower than
   DEC's optimized code (section 1.2). Better VAX code from poc would
   speed up poc itself on the guest (section 3).
2. **Memory is not the problem.** poc's 15 MB peak is in line with DEC
   Ada's and optimizing VAX C's.
3. **The fixed cost is what users feel.** 3.6 s for "hello" against
   DEC Ada's 0.1 s is what decides whether small edits are pleasant.
   Reading the imports' interfaces more cheaply would help most.

### 1.4 Caveats

- poc on the guest is poc's own VAX code, with index and NIL checks
  always on.
- SIMH's CPU times depend on the host. The ratios carry over to another
  host; the seconds do not.

## 2. Measured: poc against Linux compilers on atla

On atla (Fedora 44, Intel Core i9-13900HX), poc 0.17.0 (the installed
RPM) against GCC 16.2.1's `gcc`, `g++`, GNAT (`gnatmake`), GNU Modula-2
(`gm2`) and `gfortran`, Clang 22.1.8's `clang` and `clang++`, and
LFortran 0.59.0, each at two optimization levels. Every command was pinned
to one performance core (CPU 6, `taskset`), and each figure is the
median of 3 runs. The compile is to an object file only, each run in a
fresh directory; the run-time program calls its 400 functions 50,000
times over. `host-bench.py --cpu 6` takes the measurements.

The C program's functions are `static`; the FORTRAN is the VAX file
unchanged (lfortran needs `--fixed-form --implicit-interface`); GNAT's
default checks are on except with `-gnatp`; gm2 and the C, C++ and
FORTRAN compilers check nothing by default; poc checks every index
(and every pointer, which this program has none of) always.

### 2.1 Compile time

| Compiler | Lines | hello CPU s | CPU s | Peak RSS MB | Lines per CPU s |
|---|---|---|---|---|---|
| poc `-opt 0` | 10,011 | 0.02 | 0.46 | 94 | 22,800 |
| poc `-opt 2` (default) | 10,011 | 0.02 | 2.88 | 111 | 3,500 |
| gcc `-O0` | 10,412 | 0.00 | 0.35 | 74 | 29,700 |
| gcc `-O2` | 10,412 | 0.00 | 3.21 | 147 | 3,240 |
| clang `-O0` | 10,412 | 0.00 | 0.04 | 90 | 260,000 |
| clang `-O2` | 10,412 | 0.00 | 2.08 | 126 | 5,010 |
| g++ `-O0` | 10,412 | 0.14 | 0.53 | 135 | 26,700 |
| g++ `-O2` | 10,412 | 0.14 | 3.43 | 209 | 3,170 |
| clang++ `-O0` | 10,412 | 0.09 | 0.14 | 110 | 208,000 |
| clang++ `-O2` | 10,412 | 0.09 | 4.35 | 135 | 2,440 |
| GNAT `-O0` | 10,010 | 0.01 | 0.68 | 132 | 14,900 |
| GNAT `-O2` | 10,010 | 0.01 | 4.10 | 220 | 2,450 |
| GNAT `-O2 -gnatp` | 10,010 | 0.01 | 3.72 | 225 | 2,700 |
| gm2 `-O0` | 10,012 | 0.00 | 3.25 | 249 | 3,080 |
| gm2 `-O2` | 10,012 | 0.00 | 6.22 | 450 | 1,610 |
| gfortran `-O0` | 12,807 | 0.00 | 0.51 | 95 | 25,100 |
| gfortran `-O2` | 12,807 | 0.00 | 5.07 | 180 | 2,530 |
| lfortran | 12,807 | 0.00 | 2.24 | 102 | 5,720 |
| lfortran `--fast` | 12,807 | 0.00 | 5.65 | 130 | 2,270 |

CPU is user plus system time; elapsed time was within 0.1 s of it
throughout. The lines-per-second rate leaves out the "hello" cost.

### 2.2 Running the programs

| Compiler | Run CPU s | × gcc `-O2` |
|---|---|---|
| gcc `-O2` | 2.94 | 1.0 |
| g++ `-O2` | 2.93 | 1.0 |
| GNAT `-O2 -gnatp` | 3.05 | 1.0 |
| GNAT `-O2` | 3.28 | 1.1 |
| gm2 `-O2` | 3.53 | 1.2 |
| clang `-O2` | 4.17 | 1.4 |
| clang++ `-O2` | 4.16 | 1.4 |
| gfortran `-O2` | 4.40 | 1.5 |
| gcc `-O0` | 6.63 | 2.3 |
| g++ `-O0` | 6.67 | 2.3 |
| lfortran `--fast` | 6.87 | 2.3 |
| gfortran `-O0` | 7.09 | 2.4 |
| gm2 `-O0` | 7.68 | 2.6 |
| **poc `-opt 2`** (default) | **8.08** | **2.8** |
| clang `-O0` | 11.14 | 3.8 |
| clang++ `-O0` | 11.12 | 3.8 |
| GNAT `-O0` | 12.46 | 4.3 |
| lfortran | 17.93 | 6.1 |
| **poc `-opt 0`** | **32.97** | **11.3** |

All 19 programs print 701074.

### 2.3 What it shows

1. **poc compiles as fast as the others.** At `-opt 2` it takes 2.9 s,
   between clang (2.1 s) and gcc (3.2 s), and faster than g++,
   clang++, GNAT, gfortran and gm2. Of that, poc's own work (checking
   the module and writing its LLVM IR, `-emit-llvm-ir`) is 0.17 s, about
   59,000 lines per second; the rest is clang compiling the IR (0.13 s
   at `-O0`, 2.0 s at `-O2`). At `-opt 0` poc (0.46 s) is about gcc's
   speed. Its fixed cost is 0.02 s.
2. **poc's programs run about 2.8× slower than gcc's at `-O2`, and 1.9×
   slower than clang's**, the closest comparison since both end in
   LLVM. Two causes, measured on this program:
   - poc gives every procedure, exported or not, external linkage, so
     LLVM keeps all 797 calls and cannot specialize a function for its
     constant argument. The C program's functions are `static`; made
     external, clang's program runs about 1.3× slower (gcc's barely
     changes).
   - The rest, about 1.25×, is poc's checked indexing and its floored
     `DIV` and `MOD`, which take a compare and two selects each where C's
     truncating `%` takes none. GNAT's checks, which Ada's floored `mod`
     shares, cost it only 7% (`-gnatp`), so better code here is
     possible.
3. **poc at `-opt 0` is the slowest by far** (11×): its IR keeps every
   variable in memory and clang at `-O0` leaves it there.
4. **GNU Modula-2 is the slowest compiler**, at 6.2 s and 450 MB for
   `-O2`, even at `-O0` (3.3 s), and lfortran's programs are the slowest
   but poc's at `-opt 0`.

### 2.4 Caveats

- atla also runs the VMs and the SIMH guest, so its load varies. Within
  one run the ratios hold, but the same binaries ran 30% or more slower
  an hour later (poc's 7.3–8.3 s, gcc's about 4 s), so compare seconds
  only within one table.
- The comparison is on one module. poc reads `Out`'s interface from its
  library; the others include or import little more.

## 3. Both machines

The same program, measured both ways, gives a rough measure of how much
slower the guest is than atla, and of where poc's time goes on each.

| | atla | guest | guest ÷ atla |
|---|---|---|---|
| One repetition, C at `-O2` / VAX C | 0.059 ms (gcc) | 20.7 ms | 350× |
| One repetition, poc's program | 0.16 ms | 42.9 ms | 270× |
| poc compiling the 400-function program, its own work | 0.17 s | 98.96 s | 580× |

1. **The guest runs this kind of code about 300× slower than one of
   atla's performance cores**, a little less for poc's program (where
   atla's poc code loses more to gcc than poc's VAX code loses to VAX
   C).
2. **poc's programs are 2–3× slower than the best compiler's on both
   machines**: 2.8× gcc's and 1.9× clang's on atla, 2.3× VAX
   FORTRAN's and 2.1× VAX C's on the guest. On atla the causes are known
   (section 2.3); on the guest the same checks and floored `DIV`/`MOD`
   apply, and `VaxCodeGenerator` keeps every variable in memory.
3. **poc compiling is 580× slower on the guest, against a machine ratio
   of about 300×**: on the guest poc is a program of its own VAX code,
   and that code is about 2× slower than it would be from DEC's
   optimizers, which accounts for most of the difference. The rest of
   the 9–25× gap to DEC's compilers (section 1.1) is that poc does more
   work per line than compilers written for a 1980s VAX: on atla too it
   compiles at about 59,000 lines per second of its own work, where the
   fastest compile there (clang at `-O0`) does 260,000.
