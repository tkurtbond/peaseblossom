#!/usr/bin/env python3
"""Summarize the RESULT lines TIMEIT.COM writes into a VAX log.

usage: vax-summary.py LOG...

TIMEIT.COM writes, for each timed command,
  RESULT <label>-<run> cpu=<10 ms> flt=<faults> vpeak=<pages> wspeak=<pages>
         start=<time> end=<time> status=<%X...>
This prints, for each label in the order first seen, the median over its
runs of CPU seconds, elapsed seconds, page faults and peak virtual and
working-set pages (512 bytes each), and, for a run of a built program
(VAXRUN.COM), the number the program printed just before its RESULT line.
"""
import re
import statistics
import sys
from datetime import datetime

RESULT = re.compile(
    r"RESULT (?P<label>\S+)-(?P<run>\d+) cpu=(?P<cpu>\d+) flt=(?P<flt>\d+) "
    r"vpeak=(?P<vpeak>\d+) wspeak=(?P<wspeak>\d+) start=\s*(?P<start>.+?) "
    r"end=\s*(?P<end>.+?) status=(?P<status>\S+)")


def when(s):
    return datetime.strptime(s.strip(), "%d-%b-%Y %H:%M:%S.%f")


def main():
    rows = {}
    for path in sys.argv[1:]:
        last_number = None
        with open(path, errors="replace") as f:
            for line in f:
                line = line.rstrip("\r\n")
                m = RESULT.search(line)
                if not m:
                    if re.fullmatch(r"\s*-?\d+\s*", line):
                        last_number = line.strip()
                    continue
                r = rows.setdefault(m["label"], dict(cpu=[], el=[], flt=[],
                                                     vp=[], wp=[], out=set(),
                                                     bad=set()))
                r["cpu"].append(int(m["cpu"]) / 100)
                r["el"].append((when(m["end"]) - when(m["start"]))
                               .total_seconds())
                r["flt"].append(int(m["flt"]))
                r["vp"].append(int(m["vpeak"]))
                r["wp"].append(int(m["wspeak"]))
                if m["label"].startswith("RUN-") and last_number is not None:
                    r["out"].add(last_number)
                # VMS: an odd status is success or information.
                if not int(m["status"].lstrip("%X"), 16) & 1:
                    r["bad"].add(m["status"])
                last_number = None
    print("| Label | runs | CPU s | elapsed s | page faults | VIRTPEAK | "
          "WSPEAK | output |")
    print("|---|---|---|---|---|---|---|---|")
    for label, r in rows.items():
        med = statistics.median
        out = ",".join(sorted(r["out"])) or "—"
        if r["bad"]:
            out += " status " + ",".join(sorted(r["bad"]))
        print(f"| {label} | {len(r['cpu'])} | {med(r['cpu']):.2f} | "
              f"{med(r['el']):.2f} | {med(r['flt']):.0f} | "
              f"{med(r['vp']):.0f} | {med(r['wp']):.0f} | {out} |")


main()
