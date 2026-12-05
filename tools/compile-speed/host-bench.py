#!/usr/bin/env python3
"""Compare compile time and run time of poc against other compilers on a Unix host.

usage: host-bench.py [-n N] [-r REPS] [-k RUNS] [--cpu CPU] [--work DIR]
                     [--only NAME,...] [--raw FILE]

Generates the benchmark program with gen.py (beside this script) twice:
with N functions for the compile-time measurement, and with N functions
called REPS times over for the run-time one. Then, for each compiler
configuration found on PATH:

  * compiles hello/<HELLO*> and the N-function program to an object file,
    RUNS times, each in a fresh directory (poc and gnatmake reuse what is
    up to date), timing each with /usr/bin/time;
  * builds the REPS program to an executable and runs it RUNS times,
    checking that every build prints the same total.

Prints Markdown tables of the medians: elapsed and CPU (user + system)
seconds and peak resident memory for compiling; CPU seconds for running.
--cpu pins every command to one CPU with taskset (on a hybrid CPU pick a
performance core). --raw writes every measurement, tab-separated.
The work directory (default: a fresh one under $TMPDIR or
/usr/local/sw/tmp) is removed at the end unless given with --work.
"""
import argparse
import os
import shutil
import statistics
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))

# language -> (file gen.py writes, from a base BENCH/HELLO; the name to give
# it, from bench/hello and Bench/Hello). Each tool wants its own spelling:
# gnatmake a unit's lower-case name and .adb, gm2 and poc the module's name.
SOURCES = {
    "c": ("{B}C.C", "{b}c.c"),
    "c++": ("{B}X.CPP", "{b}x.cpp"),
    "ada": ("{B}A.ADA", "{b}a.adb"),
    "m2": ("{B}M.MOD", "{M}M.mod"),
    "fortran": ("{B}F.FOR", "{b}f.f"),
    "oberon": ("{B}O.MOD", "{M}O.Mod"),
}

LFORTRAN = ["lfortran", "--fixed-form", "--implicit-interface"]


def configs():
    """(label, tool to look for, language, compile command, build command).

    In the commands {src} is the source file, {exe} the executable."""
    c = []
    for tool, lang in (("gcc", "c"), ("clang", "c"), ("g++", "c++"),
                       ("clang++", "c++")):
        for lv in ("0", "2"):
            c.append((f"{tool} -O{lv}", tool, lang,
                      [tool, f"-O{lv}", "-c", "{src}"],
                      [tool, f"-O{lv}", "-o", "{exe}", "{src}"]))
    for lv, extra in (("0", []), ("2", []), ("2", ["-gnatp"])):
        label = "GNAT -O" + lv + (" -gnatp" if extra else "")
        c.append((label, "gnatmake", "ada",
                  ["gcc", "-c", f"-O{lv}"] + extra + ["{src}"],
                  ["gnatmake", "-q", "-f", f"-O{lv}"] + extra
                  + ["{src}", "-o", "{exe}"]))
    for lv in ("0", "2"):
        c.append((f"gm2 -O{lv}", "gm2", "m2",
                  ["gm2", f"-O{lv}", "-c", "{src}"],
                  ["gm2", f"-O{lv}", "-o", "{exe}", "{src}"]))
    for lv in ("0", "2"):
        c.append((f"gfortran -O{lv}", "gfortran", "fortran",
                  ["gfortran", f"-O{lv}", "-c", "{src}"],
                  ["gfortran", f"-O{lv}", "-o", "{exe}", "{src}"]))
    for label, extra in (("lfortran", []), ("lfortran --fast", ["--fast"])):
        c.append((label, "lfortran", "fortran",
                  LFORTRAN + extra + ["-c", "{src}"],
                  LFORTRAN + extra + ["-o", "{exe}", "{src}"]))
    for lv in ("0", "2"):
        c.append((f"poc -opt {lv}", "poc", "oberon",
                  ["poc", "-compile", "-opt", lv, "{src}"],
                  ["poc", "-opt", lv, "-o", "{exe}", "{src}"]))
    return c


VERSION_COMMANDS = {
    "gcc": ["gcc", "--version"], "clang": ["clang", "--version"],
    "g++": ["g++", "--version"], "clang++": ["clang++", "--version"],
    "gnatmake": ["gnatmake", "--version"], "gm2": ["gm2", "--version"],
    "gfortran": ["gfortran", "--version"],
    "lfortran": ["lfortran", "--version"], "poc": ["poc", "-version"],
}


def first_line(cmd):
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
        return (out.stdout or out.stderr).splitlines()[0].strip()
    except (OSError, IndexError, subprocess.TimeoutExpired):
        return "?"


class Runner:
    def __init__(self, work, cpu):
        self.work = work
        self.cpu = cpu
        self.count = 0

    def fresh_dir(self):
        self.count += 1
        d = os.path.join(self.work, f"d{self.count}")
        os.mkdir(d)
        return d

    def timed(self, cmd, cwd, timeout=1800):
        """Runs cmd in cwd; returns (status, elapsed, cpu, max RSS in KB, stdout)."""
        tfile = os.path.join(self.work, "time.out")
        pin = ["taskset", "-c", str(self.cpu)] if self.cpu is not None else []
        full = ["/usr/bin/time", "-f", "%e %U %S %M", "-o", tfile] + pin + cmd
        try:
            p = subprocess.run(full, cwd=cwd, capture_output=True, text=True,
                               timeout=timeout)
        except subprocess.TimeoutExpired:
            return (None, None, None, None, "")
        with open(tfile) as f:
            last = f.read().strip().splitlines()[-1].split()
        e, u, s, m = float(last[0]), float(last[1]), float(last[2]), int(last[3])
        if p.returncode != 0 and not p.stdout:
            sys.stderr.write(f"  {' '.join(cmd)}: status {p.returncode}\n"
                             + p.stderr[-2000:])
        return (p.returncode, e, u + s, m, p.stdout)


def stage(src_dir, base, lang, dest):
    gen, name = SOURCES[lang]
    names = dict(B=base.upper(), b=base.lower(), M=base.capitalize())
    target = os.path.join(dest, name.format(**names))
    shutil.copy(os.path.join(src_dir, gen.format(**names)), target)
    return os.path.basename(target)


def fill(cmd, **kw):
    return [a.format(**kw) for a in cmd]


def med(xs):
    xs = [x for x in xs if x is not None]
    return statistics.median(xs) if xs else None


def fmt(x, digits=2):
    return "—" if x is None else f"{x:.{digits}f}"


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("-n", type=int, default=400, help="functions (default 400)")
    ap.add_argument("-r", "--reps", type=int, default=50000,
                    help="repetitions in the run-time program (default 50000)")
    ap.add_argument("-k", "--runs", type=int, default=3,
                    help="times to measure each (default 3)")
    ap.add_argument("--cpu", type=int, help="pin every command to this CPU")
    ap.add_argument("--work", help="work directory (kept)")
    ap.add_argument("--only", help="comma-separated tools (gcc,poc,...)")
    ap.add_argument("--raw", help="write every measurement to this file")
    a = ap.parse_args()

    base = os.environ.get("TMPDIR", "/usr/local/sw/tmp")
    work = a.work or tempfile.mkdtemp(prefix="host-bench.", dir=base)
    os.makedirs(work, exist_ok=True)
    try:
        run(a, work)
    finally:
        if not a.work:
            shutil.rmtree(work, ignore_errors=True)


def run(a, work):
    comp_dir = os.path.join(work, "compile")
    run_dir = os.path.join(work, "run")
    gen = os.path.join(HERE, "gen.py")
    subprocess.run([sys.executable, gen, str(a.n), comp_dir], check=True)
    subprocess.run([sys.executable, gen, str(a.n), run_dir, str(a.reps)],
                   check=True)
    hello_dir = os.path.join(HERE, "hello")
    r = Runner(work, a.cpu)
    only = set(a.only.split(",")) if a.only else None
    chosen = [c for c in configs()
              if shutil.which(c[1]) and (only is None or c[1] in only)]
    raw = open(a.raw, "w") if a.raw else None
    if raw:
        raw.write("config\tkind\trun\tstatus\telapsed\tcpu\tmaxrss_kb\toutput\n")

    def note(label, kind, i, res):
        if raw:
            st, e, cpu, m, out = res
            raw.write(f"{label}\t{kind}\t{i}\t{st}\t{e}\t{cpu}\t{m}\t"
                      f"{out.strip()}\n")
            raw.flush()

    print(f"# host-bench: N={a.n}, REPS={a.reps}, RUNS={a.runs}"
          + (f", pinned to CPU {a.cpu}" if a.cpu is not None else ""))
    print()
    for tool in sorted({c[1] for c in chosen}):
        print(f"- {tool}: {first_line(VERSION_COMMANDS[tool])}")
    print()

    results = []
    for label, tool, lang, ccmd, bcmd in chosen:
        sys.stderr.write(f"{label} ...\n")
        row = {"label": label}
        for kind, src_dir, b in (("hello", hello_dir, "hello"),
                                 ("compile", comp_dir, "bench")):
            es, cs, ms = [], [], []
            for i in range(a.runs):
                d = r.fresh_dir()
                src = stage(src_dir, b, lang, d)
                res = r.timed(fill(ccmd, src=src), d)
                note(label, kind, i + 1, res)
                if res[0] == 0:
                    es.append(res[1]); cs.append(res[2]); ms.append(res[3])
                shutil.rmtree(d)
            row[kind] = (med(es), med(cs), med(ms))
        d = r.fresh_dir()
        src = stage(run_dir, "bench", lang, d)
        b = r.timed(fill(bcmd, src=src, exe="benchexe"), d)
        note(label, "build", 1, b)
        row["build"] = b[1]
        cs, outs = [], set()
        if b[0] == 0:
            for i in range(a.runs):
                res = r.timed(["./benchexe"], d)
                note(label, "run", i + 1, res)
                if res[1] is not None:
                    cs.append(res[2])
                    outs.add(res[4].strip())
        row["run"] = med(cs)
        row["output"] = ",".join(sorted(outs)) or "—"
        shutil.rmtree(d)
        results.append(row)

    print(f"## Compiling to an object file ({a.n} functions; medians of "
          f"{a.runs})")
    print()
    print("| Compiler | hello CPU s | bench elapsed s | bench CPU s "
          "| bench peak RSS MB | lines/CPU s |")
    print("|---|---|---|---|---|---|")
    lines = {}
    for lang, (g, _) in SOURCES.items():
        with open(os.path.join(comp_dir, g.format(B="BENCH"))) as f:
            lines[lang] = sum(1 for _ in f)
    for row, c in zip(results, chosen):
        h, bch = row["hello"], row["compile"]
        rate = (lines[c[2]] / (bch[1] - h[1])
                if bch[1] and h[1] is not None and bch[1] > h[1] else None)
        print(f"| {row['label']} | {fmt(h[1])} | {fmt(bch[0])} | "
              f"{fmt(bch[1])} | {fmt(bch[2] / 1024 if bch[2] else None, 0)} "
              f"| {fmt(rate, 0)} |")
    print()
    fastest = min((row["run"] for row in results if row["run"]), default=None)
    print(f"## Running the program ({a.n} functions called {a.reps} times; "
          f"CPU s, medians of {a.runs})")
    print()
    print("| Compiler | build elapsed s | run CPU s | × fastest | output |")
    print("|---|---|---|---|---|")
    for row in results:
        rel = row["run"] / fastest if row["run"] and fastest else None
        print(f"| {row['label']} | {fmt(row['build'])} | {fmt(row['run'])} | "
              f"{fmt(rel, 1)} | {row['output']} |")
    outs = {row["output"] for row in results if row["output"] != "—"}
    print()
    print("All outputs agree." if len(outs) == 1
          else f"OUTPUTS DIFFER: {sorted(outs)}")
    if raw:
        raw.close()


main()
