# Releases since 0.6.0

The records of Peaseblossom's releases from 0.6.0 on, moved here from
`PLAN.md` on 2026-12-02; a new release's record is added at the end.
Those of 0.1.0 to 0.5.0 are in `doc/history/phases/phase-13.md`
(0.1.0), `phase-14.md` (0.2.0) and `phase-15.md` (0.3.0 to 0.5.0).

## Peaseblossom 0.6.0

What `main` had gained since 0.5.0 was released as **Peaseblossom 0.6.0**
on 2026-10-14: the unsigned integer types `SYSTEM.CARD8`..`CARD64` and
`SYSTEM.CARD`, with `Card`/`CardHex` in `Out`, `Err` and `OutStr` and
`Card` in `In` and `InStr` (`ff457c2`); every `FOR` loop ending before a
step past its final value (the same commit); `make doc-all` (`03e346e`);
and three fixes (`482375e`, `63f53c1` with `c398467`, `a9938d6`). The
RPM's `%changelog` lists them. It was made as
`doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `0627d7b` by `make set-version`, after
  `tools/check-hosts -t check-install -t check-seed` passed on atla,
  cymoril, artos and alerik (358 fixtures at each stage). rackhir passed
  `0627d7b`.
- **The tarball** came from `make distcheck` (SHA-256 `b75772ed...`,
  5047826 bytes). It is signed, with the signed tag `v0.6.0`, and
  published as a GitHub release.
- **Each package** was made from the published tarball (`makesum`; the
  `distinfo` files are committed after the release), then built and
  checked on its system: FreeBSD amd64 (alerik) and arm64 (rackhir),
  OpenBSD i386 (cymoril) and amd64 (jherek), NetBSD amd64 (artos) and
  i386 (yishana); `check.sh` on the stage, check-plist, portlint and
  pkglint clean, packing lists unchanged. Each was installed as root over
  0.5.0, checked with `check.sh` against the installed poc, removed with
  nothing of its packing list left, and installed again. `mock` built and
  checked the RPM, and on atla 0.6.0 replaces 0.5.0.
- **Clock skew.** cymoril's and jherek's OpenBSD `ntpd` trusted the QEMU
  `pvclock0` sensor, 32 minutes off after a host suspend, and the first
  builds there and on artos warned of clock skew. With the user, `sensor
  *` was commented out on both OpenBSD hosts, artos's clock was stepped
  with `ntpdate`, and the three packages were rebuilt with no warning.
- **OpenBSD's `pkg_add -u`** takes package names, not files: given a
  path it says "Problem finding" and exits 0. A newer package file given
  without `-u` updates the installed one.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` and attached to the release; every file was
  downloaded again and checked against `SHA256SUMS` and the signatures.

## Peaseblossom 0.7.0

What `main` had gained since 0.6.0 was released as **Peaseblossom 0.7.0**
on 2026-10-17: the back end for VAX/VMS 5.5-2 (Phases 15-17, merged from
`vax` at `7ec6468`), with `POCRTL`, `VMSDEF` and `VMSLIB`, the two kits
and the VAX/VMS Guide; `make install-vax` (`7ec6468`) and the
`peaseblossom-vax` packages (`f8acc71`); options after the file name
applied (`1549429`); `SYSTEM.VAL(SYSTEM.ADDRESS, E)` of an external
procedure (`ef4056a`, `f09bcb4` for the VAX); the runtime module
`Directories` (`7e25bbb`); and a note when a missing module is the VAX
runtime's (`153ce20`). The RPM's `%changelog` lists them. It was made as
`doc/developer/DEVELOPER.md` section 7 says:

- **Before the version**, every package was built from a `make dist`
  tarball repacked as 0.6.0 and never published, on all seven systems.
  That found the fixes in `a447a9a` (the seed links each module's part in
  C), `67aa737` (`check-vax.sh` in the C locale and without GNU grep's
  `\|`; `Directories` in the OpenBSD and pkgsrc packing lists; pkgsrc's
  `peaseblossom-vax` patches) and `833c792` (`check-install-vax` leaves
  the guide out on a host without pandoc). With the user, the rule was
  set that anything made with pandoc is made on atla by `make dist` and
  put in the tarball (DEVELOPER.md, section 2).
- **The version** was set in `fa7b7b2` by `make set-version`, after
  `tools/check-hosts -t check-install -t check-seed -t check-install-vax`
  passed on atla, cymoril, artos and alerik (477 fixtures at each stage;
  on the BSDs, which have no pandoc, "the guide not checked"). rackhir
  passed `fa7b7b2` (49 minutes), and `make check-vax-kit
  CHECK_VAX_KIT_FLAGS=-full` passed on the guest (33 minutes).
- **The tarball** came from `make distcheck` (SHA-256 `3d674c0d...`,
  11176549 bytes). It is signed, with the signed tag `v0.7.0`, and
  published as a GitHub release with the kits `POC-0-7-0.COM` and
  `POC-VMS-0-7-0.COM`.
- **Each package** was made from the published tarball (`makesum`; the
  `distinfo` files committed after the release, `8c744ce`), then built
  and checked on its system: FreeBSD amd64 (alerik) and arm64 (rackhir),
  OpenBSD i386 (cymoril) and amd64 (jherek), NetBSD amd64 (artos) and
  i386 (yishana); `check.sh` and `check-vax.sh` on the stage,
  check-plist, portcheck and pkglint clean, packing lists unchanged.
  Each was installed as root over the 0.6.0-named test packages, checked
  with `check.sh` and `check-vax.sh` against the installed poc from a
  fresh unpack of the tarball, removed with nothing of its packing list
  left, and installed again. `mock` built and checked the RPMs, and on
  atla 0.7.0 replaces 0.6.0, with `peaseblossom-vax`.
- **`peaseblossom-vax` after `peaseblossom`.** FreeBSD's and pkgsrc's
  `lang/peaseblossom-vax` would not stage until `peaseblossom-0.7.0` was
  installed: FreeBSD's looked for its origin in `/usr/ports`, pkgsrc's
  tried to become root. Each main package was installed first, then the
  vax port built; DEVELOPER.md, section 6, says so (`8c744ce`).
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (20 files) and attached to the release; every
  file was downloaded again, compared with the local copy and checked
  against `SHA256SUMS` and the signatures, the RPMs' with the key in a
  scratch rpm database.

## Peaseblossom 0.8.0

What `main` had gained since 0.7.0 was released as **Peaseblossom 0.8.0**
on 2026-10-21: Phase 18, poc writing VAX/VMS object files itself, with
traceback records and, with `-g`, the VMS debugger's (merged from
`vax-obj` at `f859581`); `-emit-macro32`, `-emit-vax-object` and
`-emit-vax-image` together; and poc's own source type-checking under
`-O2` again (`make check-o2`, `0f91909`). The RPM's `%changelog` lists
them. It was made as `doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `3f9b19d` by `make set-version`, after the
  gate passed on atla, cymoril, artos and alerik (483 fixtures at each
  stage, and the fixed point), with `check-install` and `check-seed` on
  atla. rackhir passed `3f9b19d` (56 minutes), and `make check-vax-kit
  CHECK_VAX_KIT_FLAGS=-full` passed on the guest (117 minutes).
- **The tarball** came from `make distcheck` (SHA-256 `40b5f798...`,
  12724566 bytes). It is signed, with the signed tag `v0.8.0`, and
  published as a GitHub release with the kits `POC-0-8-0.COM` and
  `POC-VMS-0-8-0.COM`.
- **Each package** was made from the published tarball (`makesum`; only
  the `distinfo` files changed), then built and checked on its system:
  FreeBSD amd64 (alerik) and arm64 (rackhir), OpenBSD i386 (cymoril) and
  amd64 (jherek), NetBSD amd64 (artos) and i386 (yishana); `check.sh` and
  `check-vax.sh` on the stage, check-plist, portcheck and pkglint clean
  (rackhir has no `portlint`; alerik linted the same port), packing
  lists unchanged. Each replaced 0.7.0, installed as root, `peaseblossom`
  before the FreeBSD and pkgsrc `peaseblossom-vax` ports were built, and
  was checked with `check.sh` and `check-vax.sh` against the installed
  poc from a fresh unpack of the tarball. `mock` built and checked the
  RPMs, and on atla 0.8.0 replaces 0.7.0, with `peaseblossom-vax`.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (20 files) and attached to the release; every
  file was downloaded again, compared with the local copy and checked
  against `SHA256SUMS` and the signatures, the RPMs' with the key in a
  scratch rpm database.

## Peaseblossom 0.9.0

What `main` had gained since 0.8.0 was released as **Peaseblossom 0.9.0**
on 2026-10-24: poc needing far less memory, most of all on VAX/VMS
(`doc/developer/vms-memory.md`, with the results in
`doc/developer/vms-memory-results.md`). Identifiers are interned in the
symbol table, the syntax tree and the types, and literals' text is sized
to fit (`f8cd832`..`321be40`); the VAX back end encodes each procedure
and checks each module as it writes it (`27f64bd`, `b7596fb`), and its
object writer's sorts skip a list already in order (`a0aa73f`); and the
VAX runtime's collector grows its heap to 1.5 times the live data
(`bf4af40`). poc compiling itself on the guest peaks at 15.5 MB of
virtual memory instead of 103.7 MB, with 52,507 page faults instead of
about 1.8 million and 791 s of CPU instead of about 1,510; on Unix it
peaks at 18.6 MB instead of 162.8 (OpenBSD i386) and 21.0 MB instead of
170.5 (Fedora). It was made as `doc/developer/DEVELOPER.md` section 7
says:

- **The version** was set in `d29a2a5` by `make set-version`, after the
  gate passed on atla, cymoril, artos and alerik (483 fixtures at each
  stage, the fixed point, `check-strict`, `check-install` and
  `check-seed` on each, and `check-opt2` and `check-o2` on atla).
  rackhir passed `d29a2a5`, and `make check-vax-kit
  CHECK_VAX_KIT_FLAGS=-full` passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `64ae4e32...`,
  13113764 bytes). It is signed, with the signed tag `v0.9.0`, and
  published as a GitHub release with the kits `POC-0-9-0.COM` and
  `POC-VMS-0-9-0.COM`.
- **Each package** was made from the published tarball (`makesum`; only
  the `distinfo` files changed, packing lists unchanged), then built and
  checked on its system: FreeBSD amd64 (alerik) and arm64 (rackhir),
  OpenBSD i386 (cymoril) and amd64 (jherek), NetBSD amd64 (artos) and
  i386 (yishana). Each replaced 0.8.0, installed as root (both 0.8.0
  packages deleted first: `pkg add` of 0.9.0 over them left the 0.8.0
  kits behind, unowned, on alerik, removed by hand), `peaseblossom`
  before the FreeBSD and pkgsrc `peaseblossom-vax` ports were built, and
  was checked with `check.sh` and `check-vax.sh` against the installed
  poc from a fresh unpack of the tarball. `mock` built and checked the
  RPMs, and on atla 0.9.0 replaces 0.8.0, with `peaseblossom-vax`.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (20 files) and attached to the release; every
  file was downloaded again, compared with the local copy and checked
  against `SHA256SUMS` and the signatures, the RPMs' with the key in a
  scratch rpm database.

## Peaseblossom 0.10.0

What `main` had gained since 0.9.0 was released as **Peaseblossom
0.10.0** on 2026-10-28: poc taking object files and external variables,
for linking with code written in other languages. External variables
(`9f32fbf`; `AGENTS.md`, "External variables"); object files on the
command line, linked by `-build` and put in a library by `-library`, for
LLVM (`4aa4abd`) and for the VAX (`f8a2325`, `088fd3c`), with `OBJCONVERT
-COUNTED` for an object made on VMS (`f9c309d`); each `-link` argument a
line of the VAX link's options file, and a `.opt` among the files
(`9cf0b56`, `088fd3c`); and `-target vax-dec-vms` refusing the LLVM-only
options (`1fff6e8`, `fe168d0`). One fix: a `-link` argument was cut to
255 characters (`9cf0b56`). It was made as `doc/developer/DEVELOPER.md`
section 7 says:

- **The version** was set in `d849a15` by `make set-version`, after the
  gate passed on atla, cymoril, artos and alerik (493 fixtures at each
  stage, the fixed point, `check-strict`, `check-install` and
  `check-seed` on each, and `check-opt2` and `check-o2` on atla). The
  new version first failed three VAX fixtures on the BSDs, whose
  expected records left poc's version out of the LNM record but not that
  record's length, one byte longer with "0.10.0"; they now leave the
  length out too, in the same commit. rackhir passed `d849a15`, and
  `make check-vax-kit CHECK_VAX_KIT_FLAGS=-full` passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `9b5834bd...`,
  13432230 bytes). It is signed, with the signed tag `v0.10.0`, and
  published as a GitHub release with the kits `POC-0-10-0.COM` and
  `POC-VMS-0-10-0.COM`.
- **Each package** was made from the published tarball (`makesum`; only
  the `distinfo` files changed, packing lists unchanged), then built and
  checked on its system: FreeBSD amd64 (alerik) and arm64 (rackhir),
  OpenBSD i386 (cymoril) and amd64 (jherek), NetBSD amd64 (artos) and
  i386 (yishana). Each replaced 0.9.0, installed as root (both 0.9.0
  packages deleted first), `peaseblossom` before the FreeBSD and pkgsrc
  `peaseblossom-vax` ports were built, and was checked with `check.sh`
  and `check-vax.sh` against the installed poc from a fresh unpack of
  the tarball. `mock` built and checked the RPMs, and on atla 0.10.0
  replaces 0.9.0, with `peaseblossom-vax`, checked the same way.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (20 files) and attached to the release; every
  file was downloaded again, compared with the local copy and checked
  against `SHA256SUMS` and the signatures, the RPMs' with the key in a
  scratch rpm database.

## Peaseblossom 0.10.1

One fix was released as **Peaseblossom 0.10.1** on 2026-10-28: a
library's manifest records which of its modules allocate (`module <M>
<key> allocates|-`; `2424aea`), so a program whose only `NEW` is in a
library module gets the collector. On VAX/VMS its main now sets the
stack base (before, an object held only on the stack could be freed),
and an LLVM program that never allocates no longer links the collector.
A library an older poc wrote is refused ("rebuild it"). It was made as
`doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `84cde99` by `make set-version`, which also
  removed `BUGS.md`; the gate passed on atla, cymoril, artos and alerik
  (494 fixtures at each stage, the fixed point, `check-strict`,
  `check-install` and `check-seed` on each, and `check-o2` on atla).
  rackhir passed `2424aea`, and `make check-vax-kit
  CHECK_VAX_KIT_FLAGS=-full` passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `f4070d8e...`,
  13440342 bytes). It is signed, with the signed tag `v0.10.1`, and
  published as a GitHub release with the kits `POC-0-10-1.COM` and
  `POC-VMS-0-10-1.COM`.
- **Each package** was made from the published tarball, as for 0.10.0
  (only the `distinfo` files changed, packing lists unchanged), on
  alerik, rackhir, cymoril, jherek, artos and yishana, replacing 0.10.0
  and checked against the installed poc. yishana's check first failed
  for a full `/tmp` (a 768 MB tmpfs), filled by the package scripts'
  leftover directories; they were removed and the check passed. `mock`
  built and checked the RPMs, and on atla 0.10.1 replaces 0.10.0, with
  `peaseblossom-vax`, checked the same way.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (20 files) and attached to the release; every
  file was downloaded again and checked against `SHA256SUMS` and the
  signatures, the RPMs' with the key in a scratch rpm database.

## Peaseblossom 0.11.0

What `main` had gained since 0.10.1 was released as **Peaseblossom
0.11.0** on 2026-11-02: the predeclared unsigned types and `VAL`
(`d2a9350`; `AGENTS.md`, "Predeclared unsigned types"), with
`In.HugeCard` and `InStr.HugeCard`, and libraries without a shared
object (`1a925cd`..`c633ba3`; `doc/developer/static-only-libraries.md`).
A function called as a statement is now a compile-time error (`6a8ca4b`):
the sweep of the other poc projects found seven such statements, all in
pofltk's tests, fixed there before the release. Four fixes: no `.sym`
after an error in a module's interface or an import of a file that
declares another module (`6a8ca4b`), such an import says so (`f4d36fc`),
`-compile` no longer calls a file on the command line an imported module
(`984db44`), and the repository checks out on a case-insensitive file
system (`950b2a3`). It was made as `doc/developer/DEVELOPER.md` section 7
says:

- **The version** was set in `0c335b8` by `make set-version`; the gate
  passed on atla, cymoril, artos and alerik (505 fixtures at each stage,
  the fixed point, `check-strict`, `check-install` and `check-seed` on
  each, and `check-o2` on atla). rackhir passed `0c335b8`, and `make
  check-vax-kit CHECK_VAX_KIT_FLAGS=-full` passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `3ad9d45b...`,
  13721120 bytes). It is signed, with the signed tag `v0.11.0`, and
  published as a GitHub release with the kits `POC-0-11-0.COM` and
  `POC-VMS-0-11-0.COM`.
- **Each package** was made from the published tarball, as for 0.10.0
  (only the `distinfo` files changed, packing lists unchanged), on
  alerik, rackhir, cymoril, jherek, artos and yishana, replacing 0.10.1
  and checked against the installed poc. The hosts' work trees had been
  cleaned since 0.10.1, so `ports-work/packages/All` and pkgsrc's
  `distfiles` had to be made again first. `mock` built and checked the
  RPMs, and on atla 0.11.0 replaces 0.10.1, with `peaseblossom-vax`,
  checked the same way.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (20 files) and attached to the release; every
  file was downloaded again and checked against `SHA256SUMS` and the
  signatures, the RPMs' with the key in a scratch rpm database.
- **The guest's `DUA1:[POC]`** holds 0.11.0, from the published kits.
  The tree under it held poDMSFIELDS's and poPOISE-DMS's installations
  too, built with 0.10.1, which a new poc refuses: they were deleted
  with it, by the user's decision, to be installed again built with
  0.11.0.

## Peaseblossom 0.11.1

One fix was released as **Peaseblossom 0.11.1** on 2026-11-06: ongoing
bug 18, a string literal in an array index (or a set constructor's
element, or the index of a procedure variable called as a statement)
never emitted on LLVM targets (`834fb98`; "Ongoing bug fixing", 18).
besm2_cg_po's workaround for it was removed with it. It was made as
`doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `185b849` by `make set-version`; the gate
  passed on atla, cymoril, artos and alerik (506 fixtures at each stage,
  the fixed point, `check-strict`, `check-install` and `check-seed` on
  each, and `check-o2` on atla). rackhir passed `185b849`, and `make
  check-vax-kit` passed on the guest (without `-full`: `834fb98` changed
  only the LLVM back end).
- **The tarball** came from `make distcheck` (SHA-256 `07cc9338...`,
  13727442 bytes), after `make stage2` reached the fixed point. It is
  signed, with the signed tag `v0.11.1`, and published as a GitHub
  release with the kits `POC-0-11-1.COM` and `POC-VMS-0-11-1.COM`. The
  user signed over ssh, so `gpg` ran with `--pinentry-mode loopback` in a
  terminal, not with a graphical pinentry.
- **Each package** was made from the published tarball, as for 0.11.0
  (only the `distinfo` files changed, packing lists unchanged), on
  alerik, rackhir, cymoril, jherek, artos and yishana, replacing 0.11.0
  and checked against the installed poc. artos had too little free disk
  for two work trees, so its old ones were cleaned first. rackhir's
  `peaseblossom-vax`, which the release's files do not include, was
  still building when this was written. `mock` built and checked the
  RPMs, and on atla 0.11.1 replaces 0.11.0, with `peaseblossom-vax`.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (20 files) and attached to the release; every
  file was downloaded again and checked against `SHA256SUMS` and the
  signatures, the RPMs' with the key in a scratch rpm database.
- **The guest's `DUA1:[POC]`** holds 0.11.1, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.11.0 this time.

## Peaseblossom 0.11.2

`BUILDVIAOBJ.COM` was released as **Peaseblossom 0.11.2** on
2026-11-07, the user deciding that it was enough for a release:
the base kit's procedure that rebuilds poc on VMS through the object
back end, checks the fixed point by comparing objects, and installs it
("Ongoing implementation enhancements", 11; `0388813`). The compiler is
the same as 0.11.1's. It was made as `doc/developer/DEVELOPER.md`
section 7 says:

- **The version** was set in `2fe9919` by `make set-version`; the gate
  passed on atla, cymoril, artos and alerik (506 fixtures, the fixed
  point, `check-strict`, `check-install` and `check-seed` on each).
  rackhir passed `2fe9919`. On the guest `check-vax-kit -full` passed
  on `0388813` (about an hour), and `make check-vax-kit` on `2fe9919`.
- **The tarball** came from `make distcheck` (SHA-256 `8f3a4d6d...`,
  13744035 bytes), after `make stage2` reached the fixed point. It is
  signed, with the signed tag `v0.11.2`, and published as a GitHub
  release with the kits `POC-0-11-2.COM` and `POC-VMS-0-11-2.COM`.
  Signing ran in a terminal with `--pinentry-mode loopback`, as for
  0.11.1; gpg-agent still held the key when the RPMs were signed.
- **Each package** was made from the published tarball (only the
  `distinfo` files changed, packing lists unchanged), on alerik,
  rackhir, cymoril, jherek, artos and yishana, replacing 0.11.1 and
  checked against the installed poc. `mock` built and checked the RPMs,
  and on atla 0.11.2 replaces 0.11.1, with `peaseblossom-vax`, checked
  the same way.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` and attached to the release; every file was
  downloaded again and checked against `SHA256SUMS` and the signatures,
  the RPMs' with the key in a scratch rpm database.
- **The guest's `DUA1:[POC]`** holds 0.11.2, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run).

## Peaseblossom 0.12.0

What `main` had gained since 0.11.2 was released as **Peaseblossom
0.12.0** on 2026-11-15: the runtime modules `Coroutines` and `Tasks` on
both back ends (`AGENTS.md`, "Coroutines" and "Tasks";
`doc/developer/coroutines.md`, `doc/developer/tasks.md`; merged as
`fc0f2f0`), the rules for threads and signal handlers (`c67aad2`),
Debian packages from `packaging/debian`, and `make examples` and `make
examples-vax` (`45577e9`), whose VAX/VMS kit of the guide's examples,
`POC-EXAMPLES-<version>.COM`, is now a release file. The compiler itself
is unchanged. It was made as `doc/developer/DEVELOPER.md` section 7
says:

- **The version** was set in `b5a1fa3` by `make set-version`, which
  also made the examples kit one of `make dist`'s and
  `tools/release-files`'s files. The gate passed on cymoril, artos and
  alerik (538 fixtures, the fixed point, `check-strict`,
  `check-install` and `check-seed` on each); on atla
  `vax-tasks-terminal` missed its timing while the guest was loaded,
  and passed run alone, and `check-install` and `check-seed` passed.
  rackhir passed `b5a1fa3`, and `make check-vax-kit` passed on the
  guest.
- **The tarball** came from `make distcheck` (SHA-256 `9f56670a...`,
  14336192 bytes). It is signed, with the signed tag `v0.12.0`, and
  published as a GitHub release with the kits `POC-0-12-0.COM`,
  `POC-VMS-0-12-0.COM` and `POC-EXAMPLES-0-12-0.COM`.
- **Each package** was made from the published tarball (only the
  `distinfo` files changed, packing lists unchanged), on alerik,
  rackhir, cymoril, jherek, artos and yishana, replacing 0.11.2 and
  checked against the installed poc; rackhir's `peaseblossom-vax` is
  alerik's (`FreeBSD:15:*`), not built there. The Debian packages were
  built in a `debian:trixie` container on atla (amd64; its first
  `apt-get` hung on a download for 40 minutes and was run again) and on
  sadric (arm64), where they replace 0.11.2 and were checked the same
  way. `mock` built and checked the RPMs, and on atla 0.12.0 replaces
  0.11.2, with `peaseblossom-vax`, checked the same way.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (24 files) and attached to the release; every
  file was downloaded again and checked against `SHA256SUMS` and the
  signatures, the RPMs' with the key in a scratch rpm database.
- **The guest's `DUA1:[POC]`** holds 0.12.0, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.11.2.

## Peaseblossom 0.13.0

What `main` had gained since 0.12.0 was released as **Peaseblossom
0.13.0** on 2026-11-15: `Tasks`' `AwaitReadableFor` and
`AwaitWritableFor`, a descriptor wait with a time limit, on both back
ends (`73109d2`), and a second kit of the VAX/VMS Guide's examples,
`POC-EXAMPLES-SOURCE-<version>.COM`, whose `BUILD.COM` builds them with
an installed poc and rebuilds what changed, with Queens and WordSets in
both examples kits (`5fab241`); the source kit is now a release file.
The compiler is unchanged (nothing under `src/` but `Version.Mod`); a
library from an older poc must be rebuilt. It was made as
`doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `553d968` by `make set-version`; the kit
  names in `tools/build-examples` and `tools/build-examples-source`'s
  header comments were changed by hand. The gate passed on atla,
  cymoril, artos and alerik (539 fixtures, the fixed point,
  `check-strict`, `check-install` and `check-seed` on each; atla's
  `check-opt2` 389). rackhir passed `553d968`, and `make
  check-vax-kit` passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `2e1d6d41...`,
  14351926 bytes). It is signed, with the signed tag `v0.13.0`, and
  published as a GitHub release with the kits `POC-0-13-0.COM`,
  `POC-VMS-0-13-0.COM`, `POC-EXAMPLES-0-13-0.COM` and
  `POC-EXAMPLES-SOURCE-0-13-0.COM`.
- **Each package** was made from the published tarball (only the
  `distinfo` files changed, packing lists unchanged), on alerik,
  rackhir, cymoril, jherek, artos and yishana, replacing 0.12.0 and
  checked against the installed poc; rackhir's `peaseblossom-vax` is
  alerik's. Over the office's DSL link each host's fetch of the
  tarball from GitHub took about 12 minutes, so rackhir's was copied
  into its distfiles from atla instead; the `debian:trixie` container
  on atla (amd64) took an hour, most of it `apt-get`. sadric built the
  arm64 Debian packages, which replace 0.12.0 there, checked the same
  way. `mock` built and checked the RPMs, and on atla 0.13.0 replaces
  0.12.0, with `peaseblossom-vax`, checked the same way.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (25 files) and attached to the release; every
  asset's SHA-256 as GitHub reports it matches the local file, and
  `SHA256SUMS` and its signature check.
- **The guest's `DUA1:[POC]`** holds 0.13.0, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.12.0.

## Peaseblossom 0.13.1

Ongoing bug fixing 21 was released as **Peaseblossom 0.13.1** on
2026-11-16: each coroutine's stack is registered with valgrind
(`rtl/llvm/valgrind.h`, valgrind's own header), so memcheck follows a
switch between two of them, for `Coroutines` and `Tasks` alike
(`9ddaf49`). The compiler is unchanged (nothing under `src/` but
`Version.Mod`); only the runtime library changed, so a library from an
older poc must be rebuilt. It was made as `doc/developer/DEVELOPER.md`
section 7 says:

- **The version** was set in `d76ceee` by `make set-version`; the kit
  names in `tools/build-examples` and `tools/build-examples-source`'s
  header comments were changed by hand again. The gate passed on
  cymoril, artos and alerik (540 fixtures, the fixed point,
  `check-strict`, `check-install` and `check-seed` on each); on atla
  only `vax-tasks-terminal` failed, a timing flake under the guest's
  load, which passed run again alone, as did atla's `check-install` and
  `check-seed`. rackhir passed `d76ceee`, and `make check-vax-kit`
  passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `b9d39c3a...`,
  14461933 bytes), with an uncommitted `PLAN.md` stashed while `make
  dist` ran, since it refuses a tree that differs from `HEAD`. It is
  signed, with the signed tag `v0.13.1`, and published as a GitHub
  release with the kits `POC-0-13-1.COM`, `POC-VMS-0-13-1.COM`,
  `POC-EXAMPLES-0-13-1.COM` and `POC-EXAMPLES-SOURCE-0-13-1.COM`.
- **Each package** was made from the published tarball (only the
  `distinfo` files changed, packing lists unchanged), copied to each
  host's distfiles from atla, on alerik, rackhir, cymoril, jherek,
  artos and yishana, replacing 0.13.0 and checked against the installed
  poc; rackhir's `peaseblossom-vax` is alerik's. sadric (arm64, 22
  minutes) and the `debian:trixie` container on atla (amd64) built the
  Debian packages, which replace 0.13.0 on sadric, checked the same
  way. `mock` built and checked the RPMs, and on atla 0.13.1 replaces
  0.13.0, with `peaseblossom-vax`, checked the same way.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (25 files; `DEBIAN_HOSTS="atla sadricstar"`
  away from home) and attached to the release; every asset's SHA-256
  as GitHub reports it matches the local file, and `SHA256SUMS` and its
  signature check.
- **The guest's `DUA1:[POC]`** holds 0.13.1, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.13.0.

## Peaseblossom 0.14.0

What `main` had gained since 0.13.1 was released as **Peaseblossom
0.14.0** on 2026-11-16: the runtime module `StopRequests`, on both back
ends, so that a program stops cleanly on SIGINT and SIGTERM (CTRL/C on
VMS) with no C of its own (`094363a`), and ongoing bug fixing 19, 20,
22, 23 and 24: `Tasks`' clock on VAX/VMS is the ticks since boot
(`4f2fee1`), a `TaskInput` mailbox read on VMS asks for no more than the
mailbox's message size, `TaskInput` on POSIX reads again after `EINTR`,
`vax-coroutines-asts` ends on its counts (`7c53e77`), and `Coroutines`
loads the time zones on main's stack before the first coroutine
(`094363a`). The compiler is unchanged (nothing under `src/` but
`Version.Mod`); only the runtime libraries changed, so a library from
an older poc must be rebuilt. It was made as
`doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `a410135` by `make set-version`, which
  now also sets the kit names in `tools/build-examples` and
  `tools/build-examples-source`'s header comments, changed by hand at
  0.13.0 and 0.13.1. The gate passed on atla, cymoril, artos and alerik
  (543 fixtures, the fixed point, `check-strict`, `check-install` and
  `check-seed` on each; atla's `check-opt2` 392). rackhir passed
  `a410135`, and `make check-vax-kit` passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `9014d87d...`,
  14485487 bytes). It is signed, with the signed tag `v0.14.0`, and
  published as a GitHub release with the kits `POC-0-14-0.COM`,
  `POC-VMS-0-14-0.COM`, `POC-EXAMPLES-0-14-0.COM` and
  `POC-EXAMPLES-SOURCE-0-14-0.COM`.
- **Each package** was made from the published tarball (only the
  `distinfo` files changed, packing lists unchanged), copied to each
  host's distfiles from atla, on alerik, rackhir, cymoril, jherek,
  artos and yishana, replacing 0.13.1 and checked against the installed
  poc; rackhir's `peaseblossom-vax` is alerik's. sadric (arm64, as
  `sadricstar`, 21 minutes) and the `debian:trixie` container on atla
  (amd64) built the Debian packages, which replace 0.13.1 on sadric,
  checked the same way. `mock` built and
  checked the RPMs, and on atla 0.14.0 replaces 0.13.1, with
  `peaseblossom-vax`. The package scripts, lost with the 0.13.1 scratch
  directory, were made again from the 0.12.0 session's.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (25 files; `DEBIAN_HOSTS="atla sadricstar"`)
  and attached to the release; every asset's SHA-256 as GitHub reports
  it matches the local file, and `SHA256SUMS` and its signature check.
- **The guest's `DUA1:[POC]`** holds 0.14.0, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.13.1.

## Peaseblossom 0.15.0

What `main` had gained since 0.14.0 was released as **Peaseblossom
0.15.0** on 2026-11-20: language enhancement 6, indexing a string
constant, on both back ends (`fcf8491`); library enhancements 8,
`In.Peek` (`2ab53f9`), 3, `OutStr`'s `At` twins (`6f2c778`), and 13,
memcheck no longer reporting the collector's stack scan (`fc3b145`);
`-march=i686` for a 32-bit x86 Linux target (`ba38100`); and ongoing
bug fixing 25-28 and 30-32 (`11884c6`, `feabebc`, `77d80b5`, `4af2776`,
`5e1c880`, `c65de3f`). Both the compiler and the runtime libraries
changed, so a library from an older poc must be rebuilt. It was made as
`doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `39d2137` by `make set-version`. The gate
  passed on cymoril, artos and alerik (557 fixtures, the fixed point,
  `check-strict`, `check-install` and `check-seed` on each). On atla
  `vax-asts-heap` counted 2 collections for its "3 or more" and passed
  run again alone (bug 33); the rest of atla's make check passed, and
  its `check-opt2` (401, twice), `check-install` and `check-seed`
  passed run separately. rackhir passed `39d2137`, and `make
  check-vax-kit CHECK_VAX_KIT_FLAGS=-full` passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `7293db3b...`,
  14899771 bytes). It is signed, with the signed tag `v0.15.0`, and
  published as a GitHub release with the kits `POC-0-15-0.COM`,
  `POC-VMS-0-15-0.COM`, `POC-EXAMPLES-0-15-0.COM` and
  `POC-EXAMPLES-SOURCE-0-15-0.COM`.
- **Each package** was made from the published tarball (only the
  `distinfo` files changed, packing lists unchanged), copied to each
  host's distfiles from atla, on alerik, rackhir (after its check),
  cymoril, jherek, artos and yishana, replacing 0.14.0 and checked
  against the installed poc. sadric (arm64, as `sadricstar`, 23 minutes)
  and the `debian:trixie` container on atla (amd64) built the Debian
  packages, which replace 0.14.0 on sadric, checked the same way. The
  installs on the VMs and sadric went by `ssh root@<host>`, not root
  panes. `mock` built and checked the RPMs, and on atla 0.15.0 replaces
  0.14.0, with `peaseblossom-vax`, checked the same way. The package
  scripts, lost with the 0.14.0 scratch directory, were made again from
  the 0.12.0 session's.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (25 files; `DEBIAN_HOSTS="atla sadricstar"`;
  one run stopped at a moment sadricstar did not answer, and gpg timed
  out waiting for the passphrase, so the user signed `SHA256SUMS`) and
  attached to the release; every asset's SHA-256 as GitHub reports it
  matches the local file, and `SHA256SUMS` and its signature check.
- **The guest's `DUA1:[POC]`** holds 0.15.0, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.14.0.

## Peaseblossom 0.16.0

What `main` had gained since 0.15.0 was released as **Peaseblossom
0.16.0** on 2026-12-02: implementation enhancements 15, a `NEW` the heap
cannot satisfy always trapping 11 after calling the program's
out-of-memory hooks, with `-trap-heap-exhausted` removed (`b41e4f9`),
and 16, the heap growing up to its ceiling and a `NEW` giving up there
after futile collections (`bc2c6e9`); and ongoing bug fixing 39, an
argument a command does not take reported (`d1fc9f2`), 38, an import
cycle reported as a cycle (`2e73d9e`), 35 and 40, Out's lines on
VAX/VMS kept through a fault, a `LIB$STOP` and a traceback (`ea0cd1e`,
`edbc53d`), 41, an `&` or `OR` value nested a few deep on the VAX
(`6a36e5f`), and the message of the trap for a `NEW` length that is not
positive (`83d2422`). Bugs 33, 36 and 37 (`3d17a32`, `f199862`,
`53854b9`) changed only fixtures and checks. Both the compiler and the
runtime libraries changed, so a library from an older poc must be
rebuilt. It was made as `doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `8f7c2ec` by `make set-version`. The gate
  passed on atla, cymoril, artos and alerik (563 fixtures, the fixed
  point, `check-strict`, `check-install` and `check-seed` on each, and
  atla's `check-opt2`, 403). rackhir passed `8f7c2ec` (563), and `make
  check-vax-kit` passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `85042715...`,
  15116320 bytes). It is signed, with the signed tag `v0.16.0`, and
  published as a GitHub release with the kits `POC-0-16-0.COM`,
  `POC-VMS-0-16-0.COM`, `POC-EXAMPLES-0-16-0.COM` and
  `POC-EXAMPLES-SOURCE-0-16-0.COM`.
- **Each package** was made from the published tarball (only the
  `distinfo` files changed, packing lists unchanged), copied to each
  host's distfiles from atla, on alerik, rackhir (after its check),
  cymoril, jherek, artos and yishana, replacing 0.15.0 and checked
  against the installed poc. sadric (arm64, as `sadricstar`, 21 minutes)
  and the `debian:trixie` container on atla (amd64) built the Debian
  packages, which replace 0.15.0 on sadric, checked the same way. The
  installs on the VMs and sadric went by `ssh root@<host>`. `mock`
  built the RPMs, and on atla 0.16.0 replaces 0.15.0, with
  `peaseblossom-vax`. The package scripts came from
  `~/Repos/Oberon/general/poc-release`.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (25 files; `DEBIAN_HOSTS="atla sadricstar"`;
  gpg timed out waiting for the passphrase, so the user signed
  `SHA256SUMS`) and attached to the release; every asset's size as
  GitHub reports it matches the local file, and `SHA256SUMS` and its
  signature check.
- **The guest's `DUA1:[POC]`** holds 0.16.0, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.15.0.

## Peaseblossom 0.17.0

What `main` had gained since 0.16.0 was released as **Peaseblossom
0.17.0** on 2026-12-03: implementation enhancements 18, `-verbose`'s two
levels, the Oberon source and `.sym` files poc reads and writes and then
every command it runs (`474f6fa1`), and 19, `poc -show-module <module>`,
a module's interface by its name, as voc's `showdef` (`0fd22511`). The
runtime libraries did not change, but poc refuses a library from another
version, so a library from an older poc must be rebuilt. It was made as
`doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `5927bcaa` by `make set-version`. The gate
  passed on atla, cymoril, artos and alerik (565 fixtures, the fixed
  point, `check-strict`, `check-install` and `check-seed` on each, and
  atla's `check-opt2`, 403). rackhir passed `5927bcaa` (565) on a second
  run, the first having been stopped by a SIGTERM whose sender was not
  found, with no fixture failed; `make check-vax-kit` with `-full` passed on
  the guest.
- **The tarball** came from `make distcheck` (SHA-256 `17e4dd07...`,
  15164743 bytes). It is signed, with the signed tag `v0.17.0`, and
  published as a GitHub release with the kits `POC-0-17-0.COM`,
  `POC-VMS-0-17-0.COM`, `POC-EXAMPLES-0-17-0.COM` and
  `POC-EXAMPLES-SOURCE-0-17-0.COM`.
- **Each package** was made from the published tarball (only the
  `distinfo` files changed, packing lists unchanged), copied to each
  host's distfiles from atla, on alerik, rackhir (after its check),
  cymoril, jherek, artos and yishana, replacing 0.16.0 and checked
  against the installed poc. sadric (arm64, as `sadricstar`) and the
  `debian:trixie` container on atla (amd64) built the Debian packages,
  which replace 0.16.0 on sadric. The installs on the VMs and sadric
  went by `ssh root@<host>`. `mock` built the RPMs, and on atla 0.17.0
  replaces 0.16.0, with `peaseblossom-vax`. The package scripts came
  from `~/Repos/Oberon/general/poc-release`, whose scripts were still
  0.15.0's.
- **The RPMs and `SHA256SUMS`** were signed, gathered by
  `tools/release-files` (25 files; `DEBIAN_HOSTS="atla sadricstar"`;
  gpg timed out waiting for the passphrase, so the user signed
  `SHA256SUMS`) and attached to the release; every asset's SHA-256 as
  GitHub reports it matches the local file, and `SHA256SUMS` and its
  signature check.
- **The guest's `DUA1:[POC]`** holds 0.17.0, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.16.0.

## Peaseblossom 0.18.0

What `main` had gained since 0.17.0 was released as **Peaseblossom
0.18.0** on 2026-12-08: implementation enhancement 21, compiling faster,
most of all on VAX/VMS (`774e76cd` to `53ed7917`; its record is in
`doc/history/ongoing-work.md`, and `doc/developer/performance-comparisons-after.md`
has the figures): on the SIMH MicroVAX 3900 poc compiles "hello" in 0.21 s
of CPU, not 3.3 s, a 10,000-line program in 16.4 s, not 88.9 s, and itself
in 100 s, not 773 s. poc reads each imported interface once a run; the VAX
back end writes faster code for `IN`, `ODD`, `IS`, `HUGEINT` comparisons
and `DIV`/`MOD` by a power of two, and its collector grows the heap to
twice the live data; in the LLVM back end what a module does not export
gets internal linkage. Bug 44's fix (`-strict -compile` and `-strict
-library` report every extension) and bug 43's (`GarbageCollectedHeap`
made a program on the VAX) came with it; bug 45, found and fixed before
the release, never reached one. poc refuses a library from another
version, so a library from an older poc must be rebuilt. It was made as
`doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `3ce9e27b` by `make set-version`. The gate
  passed on atla, cymoril, artos and alerik (569 fixtures, the fixed
  point, `check-strict`, `check-install` and `check-seed` on each, and
  atla's `check-opt2`, 569), atla's `vax-tasks-terminal`, the busy guest's
  timing flake, on a rerun, with atla's `check-install` and `check-seed`
  after it. rackhir passed `3ce9e27b` (569), and `make check-vax-kit`
  with `-full` passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `53e6ac02...`,
  15569873 bytes). It is signed, with the signed tag `v0.18.0`, and
  published as a GitHub release with the kits `POC-0-18-0.COM`,
  `POC-VMS-0-18-0.COM`, `POC-EXAMPLES-0-18-0.COM` and
  `POC-EXAMPLES-SOURCE-0-18-0.COM`.
- **Each package** was made from the published tarball (only the
  `distinfo` files changed, packing lists unchanged), copied to each
  host's distfiles from atla, on alerik, rackhir (after its check),
  cymoril, jherek, artos and yishana, replacing 0.17.0 and checked
  against the installed poc. sadric (arm64, as `sadricstar`) and the
  `debian:trixie` container on atla (amd64) built the Debian packages,
  which replace 0.17.0 on sadric. The installs on the VMs and sadric
  went by `ssh root@<host>`. `mock` built the RPMs, and on atla 0.18.0
  replaces 0.17.0, with `peaseblossom-vax`. The package scripts came
  from `~/Repos/Oberon/general/poc-release`.
- **The RPMs and `SHA256SUMS`** were signed by the user, gathered by
  `tools/release-files` (25 files; `DEBIAN_HOSTS="atla sadricstar"`)
  and attached to the release; every asset's SHA-256 as GitHub reports
  it matches the local file, and `SHA256SUMS` and its signature check.
- **The guest's `DUA1:[POC]`** holds 0.18.0, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.17.0.

## Peaseblossom 0.19.0

What `main` had gained since 0.18.0 was released as **Peaseblossom
0.19.0** on 2026-12-08 (`4df4c23d`): `Out.Hex`, `Err.Hex` and
`OutStr.Hex` write a blank and the low 32 bits as eight hexadecimal
digits, as voc 5.4.3's do, and the new `HexDigits(x, n)` takes the old
two-argument `Hex`'s place (`PLAN.md`, "Ongoing library enhancements",
10); `VT100.ResetBold` writes SGR 22 (bug 47); and Stage 0 is built with
voc 5.4.3, not 2.1.0 (`doc/developer/bootstrapping-with-voc.md`, "The voc
version"). A program calling `Hex(x, n)` must call `HexDigits(x, n)`. poc
refuses a library from another version, so a library from an older poc
must be rebuilt. It was made as `doc/developer/DEVELOPER.md` section 7
says:

- **The version** was set in `8db37914` by `make set-version`. The gate
  passed on atla, cymoril, artos and alerik (569 fixtures, the fixed
  point, `check-strict`, `check-install` and `check-seed` on each, and
  atla's `check-opt2`, 405 at each stage). rackhir passed `4df4c23d`
  (569) and `8db37914` (569), and `make check-vax-kit` passed on the
  guest.
- **The tarball** came from `make distcheck` (SHA-256 `53f4ef2c...`,
  15590714 bytes). It is signed, with the signed tag `v0.19.0`, and
  published as a GitHub release with the kits `POC-0-19-0.COM`,
  `POC-VMS-0-19-0.COM`, `POC-EXAMPLES-0-19-0.COM` and
  `POC-EXAMPLES-SOURCE-0-19-0.COM`.
- **Each package** was made from the published tarball (only the
  `distinfo` files changed, packing lists unchanged), copied to each
  host's distfiles from atla, on alerik, rackhir (after its check),
  cymoril, jherek, artos and yishana, replacing 0.18.0 and checked
  against the installed poc. sadric (arm64, as `sadricstar`) and the
  `debian:trixie` container on atla (amd64) built the Debian packages,
  which replace 0.18.0 on sadric. The installs on the VMs and sadric
  went by `ssh root@<host>`. `mock` built the RPMs, and on atla 0.19.0
  replaces 0.18.0, with `peaseblossom-vax`. The package scripts came
  from `~/Repos/Oberon/general/poc-release`.
- **The RPMs** were signed by the user; `tools/release-files` gathered
  them and the packages (25 files; `DEBIAN_HOSTS="atla sadricstar"`),
  signed `SHA256SUMS` itself, and they were attached to the release; every asset's SHA-256 as GitHub reports
  it matches the local file, and `SHA256SUMS` and its signature check.
- **The guest's `DUA1:[POC]`** holds 0.19.0, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.18.0.

## Peaseblossom 0.20.0

What `main` had gained since 0.19.0 was released as **Peaseblossom
0.20.0** on 2026-12-12 (`37902763`, the merge of `pocls`): `poc -check
-index` writes a name index for a language server such as pocls, each
name's declaration, what each use refers to, fields and type-bound
procedures and which each overrides, and where each procedure, record
and module ends (`poc-index 2`; not in poc on VAX/VMS; `PLAN.md`,
"Ongoing implementation enhancements", 25); the parser recovers after a
mistake, with one message for each, and reports an `IF`, `CASE`,
`WHILE`, `FOR`, `LOOP` or `WITH` with no `END` where the block's name is
read (item 25, step 3); `SIZE` of a type that holds an undeclared type no
longer stops poc with a floating point exception (bug 48); and a record
that holds an extension of itself with no pointer between is refused
(bug 49). poc refuses a library from another version, so a library from
an older poc must be rebuilt. It was made as
`doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `e7fd1f17` by `make set-version`. The gate
  passed on atla, cymoril, artos and alerik (573 fixtures, the fixed
  point, `check-strict`, `check-install` and `check-seed` on each, and
  atla's `check-opt2`, 409 at each stage). On atla `doc-vax-guide`
  (`FAULT.MOD;2`: the file was copied to the guest twice, an FTP retry;
  no leftover file was found) and `vax-tasks-terminal` (the busy-guest
  flake) failed once and passed when rerun. rackhir passed `e7fd1f17`
  (573), and `make check-vax-kit` passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `eef07a85...`,
  15745951 bytes). It is signed, with the signed tag `v0.20.0`, and
  published as a GitHub release with the kits `POC-0-20-0.COM`,
  `POC-VMS-0-20-0.COM`, `POC-EXAMPLES-0-20-0.COM` and
  `POC-EXAMPLES-SOURCE-0-20-0.COM`.
- **Each package** was made from the published tarball (only the
  `distinfo` files changed, packing lists unchanged), copied to each
  host's distfiles from atla, on alerik, rackhir, cymoril, jherek, artos
  and yishana, replacing 0.19.0 and checked against the installed poc.
  sadric (arm64, as `sadricstar`) and the `debian:trixie` container on
  atla (amd64) built the Debian packages, which replace 0.19.0 on
  sadric. The installs on the VMs and sadric went by `ssh root@<host>`.
  `mock` built the RPMs, and on atla 0.20.0 replaces 0.19.0, with
  `peaseblossom-vax`. The package scripts came from
  `~/Repos/Oberon/general/poc-release`.
- **The RPMs** were signed by the user; `tools/release-files` gathered
  them and the packages (25 files; `DEBIAN_HOSTS="atla sadricstar"`).
  gpg timed out signing `SHA256SUMS`, which the user signed, and they
  were attached to the release; every asset's SHA-256 as GitHub reports
  it matches the local file, and `SHA256SUMS` and its signature check.
- **The guest's `DUA1:[POC]`** holds 0.20.0, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.19.0.

## Peaseblossom 0.21.0

What `main` had gained since 0.20.0 was released as **Peaseblossom
0.21.0** on 2026-12-16 (`f9db7f9c`): the runtime module `FileNames`, pure
name operations in the `unix`, `windows` and `vms` syntaxes; `Directories`
in the host's own syntax, with `FullName`, `DefaultDirectory` and a
directory listing (`OpenListing`, `NextEntry`, `CloseListing`), with which
poc lists directories without the shell (`PLAN.md`, "Ongoing library
enhancements", 9); the collector's settings from `POC_HEAP_LIMIT`,
`_CHUNK`, `_GROWTH`, `_FUTILE` and `_MARK_STACK` (item 29) and
`GarbageCollectedHeap.SetGrowthFactor` (item 28); the Reference Guide's
syntax appendices; the VMS kits' `BUILD.COM` timings; and a real constant
with an empty scale factor refused (bug 50). Incompatible:
`Directories.MakePath` is a function, `MakeSubdirectory` is the function
`SubDirectory`, and on VMS `SubDirectory` and `DirectoryFile` complete a
name they cannot handle by its text with `FullName`. It was made as
`doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `f9db7f9c` by `make set-version`. The gate
  passed on atla, cymoril, artos and alerik (581 fixtures, the fixed
  point, `check-strict`, `check-install` and `check-seed` on each, and
  atla's `check-opt2`, 415 at each stage). rackhir passed `f9db7f9c`
  (581), and `make check-vax-kit` passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `8cd502ef...`,
  16503116 bytes). It is signed, with the signed tag `v0.21.0`, and
  published as a GitHub release with the kits `POC-0-21-0.COM`,
  `POC-VMS-0-21-0.COM`, `POC-EXAMPLES-0-21-0.COM` and
  `POC-EXAMPLES-SOURCE-0-21-0.COM`.
- **Each package** was made from the published tarball, copied to each
  host's distfiles from atla, on alerik, rackhir, cymoril, jherek, artos
  and yishana, replacing 0.20.0 and checked against the installed poc.
  The OpenBSD and pkgsrc packing lists lacked `FileNames`' files (bug
  52): pkgsrc's `stage-install` refused them, and OpenBSD's `update-plist`
  put the VAX ones in `PLIST-main`. The four lists were fixed and the
  OpenBSD and NetBSD packages rebuilt with them; the tag keeps the old
  lists, and this record commits the fixed ones. sadric (arm64, as
  `sadricstar`) and the `debian:trixie` container on atla (amd64) built
  the Debian packages, which replace 0.20.0 on sadric. The installs on
  the VMs and sadric went by `ssh root@<host>`. `mock` built the RPMs,
  and on atla 0.21.0 replaces 0.20.0, with `peaseblossom-vax`. The
  package scripts came from `~/Repos/Oberon/general/poc-release`.
- **The RPMs** were signed by the user; `tools/release-files` gathered
  them and the packages (25 files; `DEBIAN_HOSTS="atla sadricstar"`).
  gpg timed out signing `SHA256SUMS`, which the user signed, and they
  were attached to the release; the downloaded assets check against
  `SHA256SUMS`, and it and its signature against the local files.
- **The guest's `DUA1:[POC]`** holds 0.21.0, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.20.0.

## Peaseblossom 0.22.0

What `main` had gained since 0.21.0 was released as **Peaseblossom
0.22.0** on 2026-12-22 (`24dee449`): large arrays and records copied by
`memmove`, not as one LLVM value, which had taken clang from half a minute
to hours on some modules (`PLAN.md`, item 30; `ongoing-work.md` has the
account); a named string constant passed to an `ARRAY n OF CHAR` value or
read-only parameter, and a guarded `VAR` record parameter used as a value
(bug 53). Incompatible: the LLVM back end passes a value parameter of more
than 16 bytes by its address, and the procedure copies it on entry, so
libraries and objects an earlier poc compiled must be rebuilt, and C code
that calls an Oberon procedure with such a parameter must pass its
address. It was made as `doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `24dee449` by `make set-version`. The gate
  passed on cymoril, artos and alerik in one run. On atla `vax-reals`
  failed when the guest closed its telnet connection, which stopped the
  run there; it passed when run again, and the rest of atla's gate
  (`check-opt2`, `check-install`, `check-install-vax`, `check-seed`), run
  separately, passed. rackhir passed `24dee449` (584 fixtures), and `make
  check-vax-kit` with `-full` passed on the guest, to its fixed point.
- **The tarball** came from `make distcheck` (SHA-256 `29aa00b5...`,
  16524001 bytes). It is signed, with the signed tag `v0.22.0`, and
  published as a GitHub release with the kits `POC-0-22-0.COM`,
  `POC-VMS-0-22-0.COM`, `POC-EXAMPLES-0-22-0.COM` and
  `POC-EXAMPLES-SOURCE-0-22-0.COM`.
- **Each package** was made from the published tarball, copied to each
  host's distfiles from atla, on alerik, rackhir, cymoril, jherek, artos
  and yishana, replacing 0.21.0 and checked against the installed poc.
  No packing list needed a change. sadric (arm64, as `sadricstar`) and
  the `debian:trixie` container on atla (amd64) built the Debian
  packages, which replace 0.21.0 on sadric. The installs on the VMs and
  sadric went by `ssh root@<host>`. `rpmbuild` on atla built the RPMs, the
  source RPM was rebuilt in a clean `mock` chroot, and on atla 0.22.0
  replaces 0.21.0, with `peaseblossom-vax`. The package scripts came from
  `~/Repos/Oberon/general/poc-release`.
- **The RPMs** were signed by the user; `tools/release-files` gathered
  them and the packages (25 files; `DEBIAN_HOSTS="atla sadricstar"`) and
  signed `SHA256SUMS`, and they were attached to the release; GitHub's
  digests of the assets match the local files.
- **The guest's `DUA1:[POC]`** holds 0.22.0, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.21.0.

## Peaseblossom 0.23.0

What `main` had gained since 0.22.0 was released as **Peaseblossom
0.23.0** on 2026-12-23 (`cac3b615`): in the LLVM back end's collector, free
blocks of more than 512 bytes in 24 bins by size and a mark stack that
doubles when it is full (`PLAN.md`, items 31 and 32;
`doc/developer/collector-performance.md` has the measurements), and
`NEWS.md`, what changed in each release since 0.1.0. Nothing is
incompatible beyond the usual: libraries must be rebuilt. It was made as
`doc/developer/DEVELOPER.md` section 7 says:

- **The version** was set in `caa7a78e` by `make set-version`, and
  `NEWS.md` added in `cac3b615`, the commit tagged. The gate passed on
  cymoril, artos and alerik (585 fixtures), before `NEWS.md` was added.
  On atla eight VAX fixtures failed when the SIMH guest locked up; with
  the guest restarted, atla's whole gate passed, `NEWS.md` included.
  rackhir passed `cac3b615` (585 fixtures), and `make check-vax-kit`,
  without `-full`, passed on the guest.
- **The tarball** came from `make distcheck` (SHA-256 `7881970a...`,
  16543050 bytes). It is signed, with the signed tag `v0.23.0`, and
  published as a GitHub release with the kits `POC-0-23-0.COM`,
  `POC-VMS-0-23-0.COM`, `POC-EXAMPLES-0-23-0.COM` and
  `POC-EXAMPLES-SOURCE-0-23-0.COM`.
- **Each package** was made from that tarball, before it was published,
  on alerik, rackhir, cymoril, jherek, artos and yishana, replacing
  0.22.0 and checked against the installed poc. No packing list needed a
  change. sadric (arm64, as `sadricstar`) and the `debian:trixie`
  container on atla (amd64) built the Debian packages, which replace
  0.22.0 on sadric, checked there too. `rpmbuild` on atla built the RPMs,
  the source RPM was rebuilt in a clean `mock` chroot, and on atla 0.23.0
  replaces 0.22.0, with `peaseblossom-vax`.
- **The RPMs** were signed by the user, and so was `SHA256SUMS`, since gpg
  timed out in `tools/release-files` (`DEBIAN_HOSTS="atla sadricstar"`).
  The 25 files are attached to the release; GitHub's digests of them match
  the local files.
- **The guest's `DUA1:[POC]`** holds 0.23.0, from the published kits,
  checked as `POC2` (`HELLO.MOD` built and run). The tree held only
  0.22.0.
