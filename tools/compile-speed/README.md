# compile-speed: poc against other compilers

Tools for comparing poc's compile time, and the speed of the programs it
builds, with other compilers: DEC's on the SIMH VAX/VMS guest and GCC-,
Clang- and LLVM-based ones on a Unix host. The results and what they mean
are in `doc/developer/performance-comparisons.md`.

## The program

`gen.py N OUTDIR [REPS]` writes one program in seven languages: a shared
array of 100 integers and N functions, each a loop with an `IF`/`ELSIF`,
array reads and writes, a `WHILE` loop and a call of the previous function
with its argument halved, and a main program that calls them all and
prints a running total.

| File | Language | Compilers |
|---|---|---|
| `BENCHO.MOD` | Oberon-2 | poc |
| `BENCHC.C` | C | VAX C, gcc, clang |
| `BENCHX.CPP` | C++ | g++, clang++ |
| `BENCHF.FOR` | FORTRAN 77 with VAX extensions (`END DO`, `DO WHILE`) | VAX FORTRAN, gfortran, lfortran |
| `BENCHB.BAS` | VAX BASIC | VAX BASIC |
| `BENCHA.ADA` | Ada 83 | DEC Ada, GNAT |
| `BENCHM.MOD` | Modula-2 (PIM) | GNU Modula-2 |

With N = 400 the program has about 10,000 lines (12,800 in FORTRAN and
BASIC) and prints 113054. REPS (default 1) wraps the main program's calls
in a loop, to make the built program run long enough to time; with REPS
1 the five original files are exactly those measured on 2026-12-05.
`hello/` holds a one-line program in each language, for the fixed cost.

## On a Unix host: `host-bench.py`

    ./host-bench.py --cpu 6 --raw results/atla-<date>.tsv > results/atla-<date>.md

For every compiler on `PATH` (gcc, clang, g++, clang++, GNAT, gm2,
gfortran, lfortran, poc), each at two optimization levels (and GNAT also
with `-gnatp`), it compiles `hello` and the N-function program to an
object file RUNS times, each time in a fresh directory, then builds the
REPS program, runs it RUNS times, and checks that every build prints the
same total. It prints Markdown tables of the medians. `-n`, `-r`/`--reps`
(default 50000) and `-k`/`--runs` (default 3) change the sizes, `--only
gcc,poc` the compilers, and `--cpu` pins every command to one CPU (on a
hybrid CPU, a performance core). Its work directory goes under `$TMPDIR`
or `/usr/local/sw/tmp` and is removed at the end.

## On the VAX: `vax-bench.sh`

Uses `tools/vax-do` as the guest's `POC` account, with the
installed poc (`DUA1:[POC]SETUP`).

    ./vax-bench.sh compile      # RUN.COM and ADARUN.COM: compile time
    ./vax-bench.sh verify       # VERIFY.COM: build and run, each prints 113054
    ./vax-bench.sh run [REPS]   # VAXRUN.COM: run time (default REPS 1000)

The logs go to `results/vax-<what>-<date>.log`; `vax-summary.py LOG...`
turns their `RESULT` lines into a table of medians. Three variables
change what is run (the script's comment says more):
`VAX_BENCH_SETUP` names another poc's `SETUP.COM` on the guest, such as
one built from `make vax-kit`'s base kit in a directory of `POC`'s,
`VAX_BENCH_TAG` adds a tag to the logs' names, and `VAX_BENCH_FUNCTIONS`
sets N for `compile` and `verify` (100 is the 2,500-line version).

- `TIMEIT.COM` runs the global symbol `CMD` in a spawned subprocess and
  writes a `RESULT` line with its CPU time (10 ms units), page faults,
  peak virtual and working-set pages (512 bytes), start and end times
  and status.
- `RUN.COM` times compiling the program and hello with poc (`-compile`),
  VAX C and VAX FORTRAN (each with and without `/OPTIMIZE`) and VAX
  BASIC, 3 times each. `ADARUN.COM` does the same for DEC Ada in a
  program library of its own, then links and runs the program.
- `VAXRUN.COM` builds the REPS program with every compiler and option
  (DEC Ada also with `/NOCHECK`), then runs each image 3 times, the images
  in turn. With REPS 1000 each run takes 20-75 s, and the whole about
  20 minutes.

Every procedure deletes what it made in `POC`'s directory, and `vax-do`
deletes the files it sent.

## Results

`results/` holds the logs and tables of each run, named by host and date.
