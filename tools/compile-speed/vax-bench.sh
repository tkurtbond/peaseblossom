#!/bin/sh
# Runs the VAX/VMS comparisons on the SIMH guest through tools/vax-do, and summarizes them with vax-summary.py.
#
#   vax-bench.sh compile        compile time: poc, VAX C, FORTRAN, BASIC
#                               (RUN.COM) and DEC Ada (ADARUN.COM), the
#                               400-function program and hello, 3 runs each
#   vax-bench.sh verify         build and run the 400-function program with
#                               poc, C, FORTRAN and BASIC (VERIFY.COM): each
#                               prints 113054
#   vax-bench.sh run [REPS]     run time (VAXRUN.COM): the 400-function
#                               program calling its functions REPS times
#                               (default 1000), built with every compiler,
#                               each image run 3 times
#
# The logs are written to $OUT (default results/, beside this script) as
# vax-<what>-<date>.log, and the summary printed. Runs as the
# guest's POC account (VAX_USER=poc), whose DUA1:[POC]SETUP the procedures
# use for the installed poc. Three variables change that:
#
#   VAX_BENCH_SETUP      another poc's SETUP.COM, by its full VMS name
#                        (DUA1:[USERS.POC.PERFMAIN]SETUP: a kit installed
#                        there by make vax-kit's base kit and its @BUILD)
#   VAX_BENCH_TAG        added to each log's name, vax-<what>-<tag>-<date>.log
#   VAX_BENCH_FUNCTIONS  the program's functions for compile and verify
#                        (default 400; 100 is the 2,500-line version)
set -eu
here=$(cd "$(dirname "$0")" && pwd)
tools=$(cd "$here/.." && pwd)
OUT=${OUT:-$here/results}
what=${1:-}
reps=${2:-1000}
setup=${VAX_BENCH_SETUP:-DUA1:[POC]SETUP}
functions=${VAX_BENCH_FUNCTIONS:-400}
date=${VAX_BENCH_TAG:+$VAX_BENCH_TAG-}$(date +%Y-%m-%d)
mkdir -p "$OUT"
work=$(mktemp -d "${TMPDIR:-/usr/local/sw/tmp}/vax-bench.XXXXXX")
trap 'rm -rf "$work"' EXIT INT TERM
# the procedures, each with its @SETUP naming $setup
mkdir "$work/proc"
for f in RUN.COM ADARUN.COM VERIFY.COM VAXRUN.COM TIMEIT.COM; do
    sed "s|@DUA1:\[POC\]SETUP|@$setup|" "$here/$f" > "$work/proc/$f"
done
proc=$work/proc

vax_do() { # <timeout s> <log name> <proc> <files>...
    timeout=$1 log=$2
    shift 2
    VAX_USER=poc VAX_DO_TIMEOUT=$timeout "$tools/vax-do" -o "$work" \
        "$@" > "$work/vax-do.out" 2>&1 || {
        tail -5 "$work/vax-do.out" >&2
        echo "vax-bench: $(basename "$3") failed" >&2
    }
    cp "$work/VAXDO.LOG" "$OUT/$log" 2>/dev/null ||
        cp "$work/vax-do.out" "$OUT/$log"
    echo "log: $OUT/$log"
}

case $what in
compile)
    python3 "$here/gen.py" "$functions" "$work/n"
    n=$work/n h=$here/hello
    vax_do 7200 "vax-compile-$date.log" "$proc/RUN.COM" "$proc/TIMEIT.COM" \
        "$n/BENCHO.MOD" "$n/BENCHC.C" "$n/BENCHF.FOR" "$n/BENCHB.BAS" \
        "$h/HELLOO.MOD" "$h/HELLOC.C" "$h/HELLOF.FOR" "$h/HELLOB.BAS"
    vax_do 3600 "vax-compile-ada-$date.log" "$proc/ADARUN.COM" \
        "$proc/TIMEIT.COM" "$n/BENCHA.ADA" "$h/HELLOA.ADA"
    python3 "$here/vax-summary.py" "$OUT/vax-compile-$date.log" \
        "$OUT/vax-compile-ada-$date.log"
    ;;
verify)
    python3 "$here/gen.py" "$functions" "$work/n"
    n=$work/n
    vax_do 3600 "vax-verify-$date.log" "$proc/VERIFY.COM" \
        "$n/BENCHO.MOD" "$n/BENCHC.C" "$n/BENCHF.FOR" "$n/BENCHB.BAS"
    grep -A1 '^OUT ' "$OUT/vax-verify-$date.log"
    ;;
run)
    python3 "$here/gen.py" 400 "$work/r" "$reps"
    r=$work/r
    vax_do 14400 "vax-run-$reps-$date.log" "$proc/VAXRUN.COM" \
        "$proc/TIMEIT.COM" "$r/BENCHO.MOD" "$r/BENCHC.C" "$r/BENCHF.FOR" \
        "$r/BENCHB.BAS" "$r/BENCHA.ADA"
    python3 "$here/vax-summary.py" "$OUT/vax-run-$reps-$date.log"
    ;;
*)
    sed -n '2,/^set -eu/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2
    exit 2
    ;;
esac
