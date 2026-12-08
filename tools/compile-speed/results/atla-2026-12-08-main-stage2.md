# host-bench: N=400, REPS=50000, RUNS=3, pinned to CPU 6

- poc: poc 0.17.0 (f2d9c448-dirty)

## Compiling to an object file (400 functions; medians of 3)

| Compiler | hello CPU s | bench elapsed s | bench CPU s | bench peak RSS MB | lines/CPU s |
|---|---|---|---|---|---|
| poc -opt 0 | 0.01 | 0.30 | 0.30 | 93 | 34521 |
| poc -opt 2 | 0.01 | 19.77 | 19.70 | 130 | 508 |

## Running the program (400 functions called 50000 times; CPU s, medians of 3)

| Compiler | build elapsed s | run CPU s | × fastest | output |
|---|---|---|---|---|
| poc -opt 0 | 0.33 | 22.47 | 4.7 | 701074 |
| poc -opt 2 | 3.07 | 4.78 | 1.0 | 701074 |

All outputs agree.
