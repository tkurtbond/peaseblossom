#!/usr/bin/env python3
"""Generate the same benchmark program in Oberon-2, C, C++, FORTRAN, VAX BASIC,
Ada and Modula-2.

usage: gen.py N OUTDIR [REPS]
  -> OUTDIR/BENCHO.MOD (Oberon-2)  BENCHC.C (C)      BENCHX.CPP (C++)
            BENCHF.FOR (FORTRAN)   BENCHB.BAS (BASIC) BENCHA.ADA (Ada 83)
            BENCHM.MOD (Modula-2, PIM as in GNU Modula-2)

With REPS (default 1) above 1 the main program calls the N functions REPS
times over, keeping its running total, so that the built program runs long
enough to time. With REPS 1 the files are exactly those of the compile-speed
measurements of 2026-12-05.

The program: a shared array A of 100 integers, N functions P0..P(N-1) of
one integer argument, each looping over 1..n with conditionals, array
reads and writes, a WHILE loop, and a call of the previous function with
n halved; the main program calls each and prints a running total. All
values stay non-negative and below 2^31, so MOD/DIV agree everywhere.
"""
import os
import sys


def consts(k):
    return dict(k=k, c1=2 + k % 5, c2=1 + k % 9, c3=3 + k % 4, c4=7 + k % 11,
                c5=1 + k % 13)


def arg(k):
    return 20 + k % 60


def calls(n, reps, call, indent, loop_open, loop_close):
    """The main program's calls of P0..P(n-1), inside a loop when reps > 1."""
    if reps == 1:
        return [indent + call(k) for k in range(n)]
    return ([indent + loop_open] + [indent + "  " + call(k) for k in range(n)]
            + [indent + loop_close])


def oberon(n, reps=1):
    rv = ", r" if reps > 1 else ""
    o = ["MODULE BenchO;", "", "IMPORT Out;", "",
         "VAR a: ARRAY 100 OF LONGINT;", f"  total, k{rv}: LONGINT;", ""]
    for k in range(n):
        c = consts(k)
        o += [f"PROCEDURE P{k}(n: LONGINT): LONGINT;",
              "  VAR i, s, t, u: LONGINT;",
              "BEGIN",
              f"  s := {k}; t := 0; u := 0;",
              "  FOR i := 1 TO n DO",
              f"    IF i MOD {c['c1']} = 0 THEN",
              f"      s := s + i * {c['c2']}",
              f"    ELSIF i MOD {c['c3']} = 1 THEN",
              f"      s := s + {c['c4']}",
              "    ELSE",
              "      t := t + 1",
              "    END;",
              f"    a[(i + {k}) MOD 100] := s MOD 1000;",
              f"    u := u + a[(i * {c['c5']}) MOD 100]",
              "  END;",
              "  WHILE s > 1000 DO",
              "    s := s DIV 2",
              "  END;"]
        if k > 0:
            o += ["  IF n > 1 THEN", f"    u := u + P{k - 1}(n DIV 2)", "  END;"]
        o += ["  RETURN (s + t + u) MOD 100000", f"END P{k};", ""]
    o += ["BEGIN", "  FOR k := 0 TO 99 DO", "    a[k] := 0", "  END;", "  total := 0;"]
    o += calls(n, reps, lambda k: f"total := (total + P{k}({arg(k)})) MOD 1000000;",
               "  ", f"FOR r := 1 TO {reps} DO", "END;")
    o += ["  Out.Int(total, 0); Out.Ln", "END BenchO.", ""]
    return o


def c_lang(n, reps=1, cplusplus=False):
    head = "#include <iostream>" if cplusplus else "#include <stdio.h>"
    o = [head, "", "static int a[100];", ""]
    for k in range(n):
        c = consts(k)
        o += [f"static int P{k}(int n)", "{",
              "    int i, s, t, u;", "",
              f"    s = {k}; t = 0; u = 0;",
              "    for (i = 1; i <= n; i++) {",
              f"        if (i % {c['c1']} == 0) {{",
              f"            s = s + i * {c['c2']};",
              f"        }} else if (i % {c['c3']} == 1) {{",
              f"            s = s + {c['c4']};",
              "        } else {",
              "            t = t + 1;",
              "        }",
              f"        a[(i + {k}) % 100] = s % 1000;",
              f"        u = u + a[(i * {c['c5']}) % 100];",
              "    }",
              "    while (s > 1000) {",
              "        s = s / 2;",
              "    }"]
        if k > 0:
            o += ["    if (n > 1) {", f"        u = u + P{k - 1}(n / 2);", "    }"]
        o += ["    return (s + t + u) % 100000;", "}", ""]
    rv = ", r" if reps > 1 else ""
    o += ["int main(void)", "{", f"    int k, total{rv};", "",
          "    for (k = 0; k <= 99; k++) {", "        a[k] = 0;", "    }",
          "    total = 0;"]
    o += calls(n, reps, lambda k: f"total = (total + P{k}({arg(k)})) % 1000000;",
               "    ", f"for (r = 1; r <= {reps}; r++) {{", "}")
    if cplusplus:
        o += ["    std::cout << total << '\\n';", "    return 0;", "}", ""]
    else:
        # VMS: 1 is success; elsewhere the run scripts ignore the status.
        o += ['    printf("%d\\n", total);', "    return 1;", "}", ""]
    return o


def fortran(n, reps=1):
    s = "      "  # statement field starts in column 7
    rv = ", R" if reps > 1 else ""
    o = [s + "PROGRAM BENCHF", s + "IMPLICIT NONE", s + "INTEGER A(0:99)",
         s + "COMMON /G/ A", s + f"INTEGER K, TOTAL{rv}"]
    for k in range(n):
        o.append(s + f"INTEGER P{k}")
    o += [s + "DO K = 0, 99", s + "    A(K) = 0", s + "END DO", s + "TOTAL = 0"]
    o += calls(n, reps, lambda k: f"TOTAL = MOD(TOTAL + P{k}({arg(k)}), 1000000)",
               s, f"DO R = 1, {reps}", "END DO")
    o += [s + "WRITE (6, '(I10)') TOTAL", s + "END", ""]
    for k in range(n):
        c = consts(k)
        o += [s + f"INTEGER FUNCTION P{k}(N)", s + "IMPLICIT NONE",
              s + "INTEGER N", s + "INTEGER A(0:99)", s + "COMMON /G/ A",
              s + "INTEGER I, S, T, U"]
        if k > 0:
            o.append(s + f"INTEGER P{k - 1}")
        o += [s + f"S = {k}", s + "T = 0", s + "U = 0",
              s + "DO I = 1, N",
              s + f"    IF (MOD(I, {c['c1']}) .EQ. 0) THEN",
              s + f"        S = S + I * {c['c2']}",
              s + f"    ELSE IF (MOD(I, {c['c3']}) .EQ. 1) THEN",
              s + f"        S = S + {c['c4']}",
              s + "    ELSE",
              s + "        T = T + 1",
              s + "    END IF",
              s + f"    A(MOD(I + {k}, 100)) = MOD(S, 1000)",
              s + f"    U = U + A(MOD(I * {c['c5']}, 100))",
              s + "END DO",
              s + "DO WHILE (S .GT. 1000)",
              s + "    S = S / 2",
              s + "END DO"]
        if k > 0:
            o += [s + "IF (N .GT. 1) THEN", s + f"    U = U + P{k - 1}(N / 2)",
                  s + "END IF"]
        o += [s + "P{0} = MOD(S + T + U, 100000)".format(k), s + "END", ""]
    return o


def basic(n, reps=1):
    t = "\t"
    opt = t + "OPTION TYPE = EXPLICIT, SIZE = INTEGER LONG"
    com = t + "COMMON (G) LONG A(99)"
    rv = ", R" if reps > 1 else ""
    o = [opt, com, t + f"DECLARE LONG K, TOTAL{rv}"]
    for k in range(n):
        o.append(t + f"EXTERNAL LONG FUNCTION P{k}(LONG)")
    o += [t + "FOR K = 0 TO 99", t + "    A(K) = 0", t + "NEXT K", t + "TOTAL = 0"]
    o += calls(n, reps, lambda k: f"TOTAL = MOD(TOTAL + P{k}({arg(k)}), 1000000)",
               t, f"FOR R = 1 TO {reps}", "NEXT R")
    o += [t + "PRINT TOTAL", t + "END", ""]
    for k in range(n):
        c = consts(k)
        o += [t + f"FUNCTION LONG P{k}(LONG N)", opt, com]
        if k > 0:
            o.append(t + f"EXTERNAL LONG FUNCTION P{k - 1}(LONG)")
        o += [t + "DECLARE LONG I, S, T, U",
              t + f"S = {k}", t + "T = 0", t + "U = 0",
              t + "FOR I = 1 TO N",
              t + f"    IF MOD(I, {c['c1']}) = 0 THEN",
              t + f"        S = S + I * {c['c2']}",
              t + "    ELSE",
              t + f"        IF MOD(I, {c['c3']}) = 1 THEN",
              t + f"            S = S + {c['c4']}",
              t + "        ELSE",
              t + "            T = T + 1",
              t + "        END IF",
              t + "    END IF",
              t + f"    A(MOD(I + {k}, 100)) = MOD(S, 1000)",
              t + f"    U = U + A(MOD(I * {c['c5']}, 100))",
              t + "NEXT I",
              t + "WHILE S > 1000",
              t + "    S = S / 2",
              t + "NEXT"]
        if k > 0:
            o += [t + "IF N > 1 THEN", t + f"    U = U + P{k - 1}(N / 2)",
                  t + "END IF"]
        o += [t + f"P{k} = MOD(S + T + U, 100000)", t + "END FUNCTION", ""]
    return o


def ada(n, reps=1):
    o = ["with Text_IO;", "procedure BenchA is", "",
         "   A : array (0 .. 99) of Integer;", "   Total : Integer;", ""]
    for k in range(n):
        c = consts(k)
        o += [f"   function P{k} (N : Integer) return Integer is",
              "      S, T, U : Integer;",
              "   begin",
              f"      S := {k}; T := 0; U := 0;",
              "      for I in 1 .. N loop",
              f"         if I mod {c['c1']} = 0 then",
              f"            S := S + I * {c['c2']};",
              f"         elsif I mod {c['c3']} = 1 then",
              f"            S := S + {c['c4']};",
              "         else",
              "            T := T + 1;",
              "         end if;",
              f"         A ((I + {k}) mod 100) := S mod 1000;",
              f"         U := U + A ((I * {c['c5']}) mod 100);",
              "      end loop;",
              "      while S > 1000 loop",
              "         S := S / 2;",
              "      end loop;"]
        if k > 0:
            o += ["      if N > 1 then", f"         U := U + P{k - 1} (N / 2);",
                  "      end if;"]
        o += ["      return (S + T + U) mod 100000;", f"   end P{k};", ""]
    o += ["begin", "   for K in 0 .. 99 loop", "      A (K) := 0;", "   end loop;",
          "   Total := 0;"]
    o += calls(n, reps, lambda k: f"Total := (Total + P{k} ({arg(k)})) mod 1000000;",
               "   ", f"for R in 1 .. {reps} loop", "end loop;")
    o += ["   Text_IO.Put_Line (Integer'Image (Total));", "end BenchA;", ""]
    return o


def modula2(n, reps=1):
    rv = ", r" if reps > 1 else ""
    o = ["MODULE BenchM;", "", "FROM NumberIO IMPORT WriteInt;",
         "FROM StrIO IMPORT WriteLn;", "",
         "VAR a: ARRAY [0..99] OF INTEGER;", f"  total, k{rv}: INTEGER;", ""]
    for k in range(n):
        c = consts(k)
        o += [f"PROCEDURE P{k}(n: INTEGER): INTEGER;",
              "  VAR i, s, t, u: INTEGER;",
              "BEGIN",
              f"  s := {k}; t := 0; u := 0;",
              "  FOR i := 1 TO n DO",
              f"    IF i MOD {c['c1']} = 0 THEN",
              f"      s := s + i * {c['c2']}",
              f"    ELSIF i MOD {c['c3']} = 1 THEN",
              f"      s := s + {c['c4']}",
              "    ELSE",
              "      t := t + 1",
              "    END;",
              f"    a[(i + {k}) MOD 100] := s MOD 1000;",
              f"    u := u + a[(i * {c['c5']}) MOD 100]",
              "  END;",
              "  WHILE s > 1000 DO",
              "    s := s DIV 2",
              "  END;"]
        if k > 0:
            o += ["  IF n > 1 THEN", f"    u := u + P{k - 1}(n DIV 2)", "  END;"]
        o += ["  RETURN (s + t + u) MOD 100000", f"END P{k};", ""]
    o += ["BEGIN", "  FOR k := 0 TO 99 DO", "    a[k] := 0", "  END;", "  total := 0;"]
    o += calls(n, reps, lambda k: f"total := (total + P{k}({arg(k)})) MOD 1000000;",
               "  ", f"FOR r := 1 TO {reps} DO", "END;")
    o += ["  WriteInt(total, 0); WriteLn", "END BenchM.", ""]
    return o


def main():
    if len(sys.argv) not in (3, 4):
        sys.exit("usage: gen.py N OUTDIR [REPS]")
    n, out = int(sys.argv[1]), sys.argv[2]
    reps = int(sys.argv[3]) if len(sys.argv) == 4 else 1
    os.makedirs(out, exist_ok=True)
    for name, lines in (("BENCHO.MOD", oberon(n, reps)),
                        ("BENCHC.C", c_lang(n, reps)),
                        ("BENCHX.CPP", c_lang(n, reps, cplusplus=True)),
                        ("BENCHF.FOR", fortran(n, reps)),
                        ("BENCHB.BAS", basic(n, reps)),
                        ("BENCHA.ADA", ada(n, reps)),
                        ("BENCHM.MOD", modula2(n, reps))):
        with open(os.path.join(out, name), "w") as f:
            f.write("\n".join(lines))


main()
