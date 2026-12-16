# rtl/common

Runtime modules in plain Oberon-2 that every target shares: no `SYSTEM`,
no `NEW`, no external procedures, nothing that asks the system. One
source serves them all instead of a copy in each target's directory
(decided with the user 2026-10-10; `PLAN.md`, library item 9).

- `make` and the bootstrap stages build them into `poc-rtl` with
  `rtl/llvm`'s modules (`COMMON_RTL_SRCS` in `GNUmakefile`), and the
  VAX/VMS runtime library `POCRTL` takes them with `rtl/vax`'s: `poc
  -target vax-dec-vms -library POCRTL rtl/vax/*.Mod rtl/common/*.Mod
  rtl/vax/PocRtl.mar rtl/vax/CoroutineSwitch.mar` (`VAX_RTL_SRCS`,
  `tools/bootstrap/make-vax-kit`). A program built from source puts this
  directory on its import path beside its target's (`tools/vax-suite`).
- `make check-strict` and `make check-o2` check them as they check poc's
  own source: strict `Oberon2.pdf`, and type-correct under `-O2`.
- `tools/rtl-reference` puts them in the Reference Guide's runtime
  chapter with `rtl/llvm`'s, and `tools/check-file-names` treats their
  names as the runtime's.

Modules:

- `FileNames.Mod` - file names taken apart and put together in the syntax
  of Unix, Windows or VMS, whatever the host: `Split` into node, device,
  directory, name, extension and version; the parts; the questions
  (`IsRooted`, `IsComplete`, `IsInDirectory`, `SameName`, `IsValidName`,
  ...); `Merge`, `MakePath`, `Compose`, `ReplaceExtension`,
  `SubDirectory`, `DirectoryFile`, `AsDirectory`, `ParentDirectory` and
  `RelativeName`. The design and the survey behind it are
  `doc/research/file-name-operations-survey.md`, section 5. Fixture
  `llvm-file-names` runs a table of names through every procedure in
  every syntax, under both size models, and is in the VAX suite.
