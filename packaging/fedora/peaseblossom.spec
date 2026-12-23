# Fedora RPM for poc, the Peaseblossom Oberon-2 compiler (PLAN.md, Phase 13
# step 8). Built from the release tarball (make dist), which carries poc's
# own LLVM IR as seed/, so clang alone builds poc: voc is not needed.
#
#   make dist
#   rpmbuild -ba --define "_sourcedir $PWD/build/dist" packaging/fedora/peaseblossom.spec
#
# The runtime library, poc-rtl, is installed where poc looks for it,
# beside its own directory: %%{_prefix}/lib/poc/<triple>/<O2|OC>[-g]/, as
# gcc keeps its target files under %%{_prefix}/lib/gcc (not %%{_libdir}).
#
# The subpackage peaseblossom-vax has what poc -target vax-dec-vms needs
# besides (make install-vax): the libraries POCRTL, VMSDEF and VMSLIB in
# %%{_prefix}/lib/poc/vax-dec-vms/, the kits of poc for VAX/VMS, and the
# VAX/VMS Guide. It is all text, so noarch, and needs poc of its own
# version, which refuses a library another version wrote.

# poc-rtl's -g copies keep their debugging information; poc itself has
# none to split off, and is stripped in %%install.
%global debug_package %{nil}
%global __brp_strip %{nil}
%global _preserve_static_debuginfo 1
# libpoc-rtl.so is for programs poc builds, which find it by their run-time
# path, not for the system's library search
%global __provides_exclude_from ^%{_prefix}/lib/poc/.*$

Name:           peaseblossom
Version:        0.23.0
Release:        1%{?dist}
Summary:        Oberon-2 compiler (poc) using LLVM

# rtl/llvm/valgrind.h and memcheck.h, compiled into poc-rtl's Coroutines and
# GarbageCollectedHeap, are bzip2-1.0.6 (BSD-style)
License:        BSD-3-Clause AND bzip2-1.0.6
URL:            https://github.com/tkurtbond/peaseblossom
Source0:        %{url}/releases/download/v%{version}/%{name}-%{version}.tar.gz

# the seed has been checked on x86_64 only (seed/64 is for every 64-bit
# target, but poc has not been run on aarch64 Linux)
ExclusiveArch:  x86_64

BuildRequires:  clang
BuildRequires:  make
BuildRequires:  gawk
BuildRequires:  diffutils
# check.sh renders poc(1)
BuildRequires:  man-db
BuildRequires:  util-linux
# poc compiles and links every program with clang
Requires:       clang

%description
poc, the Peaseblossom Oberon Compiler, compiles Oberon-2 (the report by
H. Moessenboeck and N. Wirth) through LLVM: each module to LLVM IR, which
clang compiles and links. It comes with its runtime library, poc-rtl
(Oakwood's and Vishap Oberon's library modules), for both of its size
models, -O2 and -OC, and the User's Guide and Reference Guide.

%package        vax
Summary:        VAX/VMS target for poc: runtime libraries, VMS kits and guide
BuildArch:      noarch
Requires:       %{name} = %{version}-%{release}

%description    vax
What poc -target vax-dec-vms needs besides poc itself, which has the VAX
back end built in: the VAX runtime library POCRTL and the libraries of
VMS's own interfaces, VMSDEF (generated from STARLET) and VMSLIB, under
both size models, so that poc finds them as it finds poc-rtl; the two
kits that install poc on a VAX/VMS 5.5-2 system, which a program built
against these libraries needs there; and the Peaseblossom VAX/VMS Guide.

%prep
%autosetup

%build
# poc runs clang itself with its own options (doc/developer/llvm-toolchain.md), so
# the distribution's CFLAGS and LDFLAGS do not reach it. The tarball has
# the VAX kits and the VAX/VMS Guide as text already: installable-vax
# builds only the libraries.
make installable installable-vax

%install
make install DESTDIR=%{buildroot} PREFIX=%{_prefix} BINDIR=%{_bindir} \
  LIBDIR=%{_prefix}/lib MANDIR=%{_mandir} DOCDIR=%{_pkgdocdir}
# LICENSE goes in %%{_licensedir} (%%license below), not with the docs too
rm %{buildroot}%{_pkgdocdir}/LICENSE
%{__strip} %{buildroot}%{_bindir}/poc
make install-vax DESTDIR=%{buildroot} PREFIX=%{_prefix} BINDIR=%{_bindir} \
  LIBDIR=%{_prefix}/lib DATADIR=%{_datadir} \
  VAXKITDIR=%{_datadir}/%{name}/vax VAXDOCDIR=%{_docdir}/%{name}-vax

%check
# what a user does with the installed poc: programs at both size models,
# -g, shared poc-rtl, a library of one's own, poc(1)
test/install/check.sh %{buildroot}%{_bindir}/poc %{_builddir}/check-install
# programs for the VAX built with it and the VAX libraries alone
test/install/check-vax.sh %{buildroot}%{_bindir}/poc %{_builddir}/check-install-vax \
  tools/bootstrap/vax-kit/check %{buildroot}%{_datadir}/%{name}/vax %{buildroot}%{_docdir}/%{name}-vax

%files
%license LICENSE
%{_bindir}/poc
%{_prefix}/lib/poc/
%exclude %{_prefix}/lib/poc/vax-dec-vms/
%{_mandir}/man1/poc.1*
%{_pkgdocdir}/

%files vax
%license LICENSE
%{_prefix}/lib/poc/vax-dec-vms/
%{_datadir}/%{name}/
%{_docdir}/%{name}-vax/

%changelog
* Wed Dec 23 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.23.0-1
- Update to 0.23.0: the garbage collector keeps free blocks of more than
  512 bytes in bins by size, not on one list searched from its start,
  and its mark stack doubles when it is full, unless the program or
  POC_HEAP_MARK_STACK set its size, so programs with many large blocks
  or deep data structures run faster. The VAX/VMS runtime's collector is
  unchanged.

* Tue Dec 22 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.22.0-1
- Update to 0.22.0: arrays and records of more than 16 bytes are copied
  by memmove, not as one LLVM value, so a module with large ones
  compiles in seconds where clang took from minutes to hours. A large
  value parameter is passed by its address, and the procedure copies it,
  so every library must be rebuilt. A named string constant can be
  passed for an ARRAY OF CHAR value or read-only parameter of any size,
  and a guarded VAR record parameter, r(T), can be used as a value.

* Wed Dec 16 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.21.0-1
- Update to 0.21.0: the runtime module FileNames takes file names apart
  and builds them, in Unix, Windows or VMS syntax; Directories has its
  procedures in the host's syntax, FullName, DefaultDirectory and a
  directory listing (OpenListing, NextEntry, CloseListing), which poc now
  uses instead of the shell. The collector's settings can be given by
  environment variables (POC_HEAP_LIMIT, _CHUNK, _GROWTH, _FUTILE,
  _MARK_STACK), and GarbageCollectedHeap.SetGrowthFactor sets how far the
  heap grows after a collection. A real constant's scale factor needs a
  digit. Incompatible: Directories.MakePath is a function, and
  MakeSubdirectory is the function SubDirectory.

* Sat Dec 12 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.20.0-1
- Update to 0.20.0: poc -check -index writes a name index, for a
  language server such as pocls: each name's declaration, what each use
  refers to, fields and type-bound procedures and which each overrides,
  and where each procedure, record and module ends (not in poc on
  VAX/VMS). The parser recovers after a mistake, with one message for
  each, and reports an IF, CASE, WHILE, FOR, LOOP or WITH with no END
  where the block's name is read. SIZE of a type that holds an
  undeclared type no longer stops poc with a floating point exception,
  and a record that holds an extension of itself with no pointer between
  is refused.

* Tue Dec 08 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.19.0-1
- Update to 0.19.0: Out.Hex, Err.Hex and OutStr.Hex write a blank and
  the low 32 bits as eight hexadecimal digits, as voc 5.4.3's, and the
  new HexDigits(x, n) takes the old two-argument Hex's place.
  VT100.ResetBold writes SGR 22. Stage 0 is built with voc 5.4.3.

* Tue Dec 08 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.18.0-1
- Update to 0.18.0: poc compiles much faster, most of all on VAX/VMS:
  on the SIMH MicroVAX 3900 "hello" takes 0.21 s of CPU, not 3.3 s, a
  10,000-line program 16.4 s, not 88.9 s, and poc itself 100 s, not
  773 s. poc reads each imported interface once a run. The VAX back end
  writes faster code for IN, ODD, IS, HUGEINT comparisons and DIV and
  MOD by a power of two, and its collector grows the heap to twice the
  live data. In the LLVM back end what a module does not export gets
  internal linkage. -strict -compile and -strict -library report every
  extension, as -strict does for a program. Libraries from an older
  poc must be rebuilt.

* Thu Dec 03 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.17.0-1
- Update to 0.17.0: poc -show-module <module> prints a module's
  interface by its name, as voc's showdef does, from a library on the
  library path or its source or .sym in the current directory or on the
  import path, its name in any case. -verbose lists the Oberon source and
  .sym files poc reads and writes, and -verbose -verbose also every
  command poc runs; -target vax-dec-vms takes it too. Libraries from an
  older poc must be rebuilt.

* Wed Dec 02 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.16.0-1
- Update to 0.16.0: a NEW the heap cannot satisfy always traps 11
  (LIB$STOP of LIB$_INSVIRMEM on VAX/VMS), never leaving NIL, after
  calling the out-of-memory hooks
  (GarbageCollectedHeap.AddOutOfMemoryHook, RemoveOutOfMemoryHook);
  -trap-heap-exhausted is removed. The collector grows the heap up to its
  ceiling, and at the ceiling a NEW fails after five collections in a row
  that each left under 2% free (SetFutileCollectionLimit), rather than
  collecting without end. poc reports an argument that the command does
  not take (a second module after -build's program, a .c or .cpp file, a
  file that does not exist) instead of ignoring it, and reports an import
  cycle among source modules as a cycle. Fixes: on VAX/VMS, Out's kept
  line is no longer lost when a fault or LIB$STOP comes before anything
  was written to SYS$OUTPUT, nor Out's lines after a warning's or an
  error's traceback; the VAX back end accepts an & or OR value nested a
  few deep; the trap for a NEW length that is not positive says zero too.
  Libraries from an older poc must be rebuilt.

* Thu Nov 19 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.15.0-1
- Update to 0.15.0: indexing a string constant, a read-only
  ARRAY m+1 OF CHAR (s[k] folds to a CHAR constant, s[i] is index-checked,
  LEN(s) is a constant), on both back ends; In.Peek; OutStr's At twins
  (CharAt, StringAt, IntAt, ...) that append at a position; memcheck no
  longer reports the collector's stack scan; poc gives clang -march=i686
  for 32-bit x86 Linux, whose default CPU used SSE2. Fixes: the collector
  no longer frees a reachable object of a record with no fields on 64-bit
  targets; In.Int, In.LongInt, InStr.Int and InStr.LongInt clear Done for
  a number too large for the variable; Files on 32-bit targets keeps a
  seek position of 2^32 or more; MAX(SYSTEM.ADDRESS) and
  MIN(SYSTEM.ADDRESS) are accepted; poc no longer crashes on a module or
  procedure with no name whose END has one; the VAX back end indexes a
  structured constant with a variable; the LLVM back end folds a constant
  selection from a structured constant. Libraries from an older poc must
  be rebuilt.

* Mon Nov 16 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.14.0-1
- Update to 0.14.0: the runtime module StopRequests, on both back ends,
  so that a program stops cleanly on SIGINT and SIGTERM (CTRL/C on
  VAX/VMS), each caught once, with a notifier that may post a
  Tasks.Event. Fixes: Tasks' deadlines on VAX/VMS no longer move when
  the clock is set (the 10 ms ticks since boot, POCRTL linked with
  SYS.STB); TaskInput reads a VMS mailbox in pieces no larger than its
  messages; TaskInput on POSIX reads again after EINTR; Coroutines loads
  the time zones on main's stack, since the first localtime overran a
  16 KiB task on NetBSD amd64 and OpenBSD i386. The compiler is
  unchanged; only the runtime libraries changed, and a library from an
  older poc must be rebuilt.

* Mon Nov 16 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.13.1-1
- Update to 0.13.1: coroutines and tasks under valgrind's memcheck, which
  now follows a switch between two coroutines' stacks, since each stack
  is registered with valgrind (rtl/llvm/valgrind.h, valgrind's own
  header, licence bzip2-1.0.6, BSD-style). The compiler is unchanged;
  only the runtime library changed, and a library from an older poc must
  be rebuilt.

* Sun Nov 15 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.13.0-1
- Update to 0.13.0: Tasks' AwaitReadableFor and AwaitWritableFor, a
  descriptor wait with a time limit, on both back ends; a second kit of
  the VAX/VMS Guide's examples, POC-EXAMPLES-SOURCE, whose BUILD.COM
  builds them with an installed poc and rebuilds what changed; Queens
  and WordSets in both examples kits. The compiler is unchanged; only the
  runtime libraries changed, and a library from an older poc must be
  rebuilt.

* Sat Nov 14 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.12.0-1
- Update to 0.12.0: the runtime modules Coroutines (Oakwood's Init and
  Transfer, with Free and DefaultStackSize) and Tasks (cooperative tasks
  over Coroutines: conditions, mutexes, channels, Select, timeouts,
  Sleep, and Post for signal handlers and ASTs), with TaskInput, on
  both back ends; the rules for threads and signal handlers; Debian
  packages; make examples and make examples-vax, which builds the
  VAX/VMS Guide's examples as a kit that unpacks itself on VMS. The
  compiler is unchanged; a library from an older poc must be rebuilt.

* Sat Nov 07 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.11.2-1
- Update to 0.11.2: the VAX/VMS base kit has BUILDVIAOBJ.COM, which
  rebuilds poc on VMS through its object back end, checks that poc so
  built compiles itself to the same objects, and installs it. The
  compiler is unchanged; a library from an older poc must be rebuilt.

* Fri Nov 06 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.11.1-1
- Update to 0.11.1: a string literal passed to a procedure called in
  an array index, a set constructor's element or a called procedure
  variable's index, a[F("ab")], is now emitted (on LLVM targets it was
  referenced but never defined, and the build failed). A library from
  an older poc must be rebuilt.

* Mon Nov 02 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.11.0-1
- Update to 0.11.0: predeclared unsigned types SHORTCARD, CARDINAL,
  LONGCARD and HUGECARD, and VAL(T, x) with no import; libraries
  without a shared object (-no-shared-library); a function procedure
  called as a statement is now an error, as the report requires, so
  programs that did so must use its result; no .sym is written after
  an error in a module's interface; an import of a file declaring
  another module says so; a file on the command line is no longer
  called an imported module.

* Wed Oct 28 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.10.1-1
- Update to 0.10.1: a library's manifest records which of its modules
  allocate, so a program whose only NEW is in a library module gets
  the collector: on VAX/VMS its main now sets the stack base (before,
  objects held only on the stack could be freed), and an LLVM program
  that never allocates no longer links the collector. A library from
  an older poc must be rebuilt.

* Wed Oct 28 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.10.0-1
- Update to 0.10.0: external variables (VAR ["C", "environ"] x: T;
  and ["VMS"] for VAX/VMS), storage another object defines; object
  files on the command line, linked by -build and put in a library by
  -library, for LLVM (.o) and for VAX/VMS (.obj, from VMS by FTP after
  OBJCONVERT -COUNTED); for VAX/VMS, Linker options files (.opt) among
  the files and -link arguments as lines of the link's options file,
  both recorded by a library; -target vax-dec-vms refuses the options
  only the LLVM back end has; and a -link argument is no longer cut to
  255 characters.

* Sat Oct 24 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.9.0-1
- Update to 0.9.0: poc needs far less memory, most of all for VAX/VMS:
  identifiers and literals are held once and sized to fit, the VAX back
  end encodes each procedure and checks each module as it writes it,
  and the VAX runtime's collector grows its heap to 1.5 times the live
  data; poc compiling itself on VAX/VMS peaks at 15.5 MB of virtual
  memory instead of 103.7 MB and takes about half the CPU time.

* Wed Oct 21 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.8.0-1
- Update to 0.8.0: for VAX/VMS, poc writes each module's object file
  itself (-vax-objects, -emit-vax-object), with traceback records and,
  with -g, records for the VMS debugger; poc on VMS builds from objects
  and needs MACRO only for the runtime's PocRtl.mar, and poc on Unix
  builds from MACRO-32 unless given -vax-objects (-vax-macro32 keeps
  the old way); -emit-macro32, -emit-vax-object and -emit-vax-image may
  be given together; and poc's own source type-checks under -O2 again
  (make check-o2).

* Sat Oct 17 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.7.0-1
- Update to 0.7.0: a back end for VAX/VMS 5.5-2 (poc -target
  vax-dec-vms), which writes MACRO-32 and a DCL procedure that assembles
  and links it, with the runtime library POCRTL and VMS's interfaces,
  VMSDEF (generated from STARLET) and VMSLIB, as object libraries and
  shareable images, ["VMS"] external procedures, and two kits that
  install poc itself on VAX/VMS; the new subpackage peaseblossom-vax,
  which installs those libraries, the kits and the VAX/VMS Guide (make
  install-vax); options after the file name are applied;
  SYSTEM.VAL(SYSTEM.ADDRESS, E) is an external procedure's address; the
  runtime module Directories; and a note when a missing module is the
  VAX runtime's, not installed.

* Wed Oct 14 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.6.0-1
- Update to 0.6.0: the unsigned integer types SYSTEM.CARD8, CARD16,
  CARD32, CARD64 and SYSTEM.CARD, with Card and CardHex in Out, Err and
  OutStr and Card in In and InStr; every FOR loop ends before a step
  past its final value, so a loop up to MAX of its type ends; make
  doc-all; and three fixes (REAL constant expressions folded in double
  precision, traps after an index or in an argument designator reported
  at the wrong place, and -strict applied to an imported module's
  procedure locals).

* Fri Oct 09 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.5.0-1
- Update to 0.5.0: SYSTEM.ADDRESS and an integer type of its width
  are assignable to each other; a build reuses an object that is up to
  date, judged by content; -lto on 32-bit x86 NetBSD when poc runs
  there; a missing import's notes name a library that has the module
  for another target; wider HTML documents; and two fixes (a module
  compiled alone had no root table for the collector, and
  -trap-location put a failed WITH of several guards at its last
  guard). Packages for OpenBSD amd64, NetBSD i386 and FreeBSD arm64 as
  well.

* Tue Oct 06 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.4.1-1
- Update to 0.4.1: a fix (ORD of a SET did not compile under -OC).

* Tue Oct 06 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.4.0-1
- Update to 0.4.0: a library records its -link arguments for the
  programs that link it; a module's part may be C++ (<Module>.cpp,
  linked by clang++); -help lists every command and option; the guides
  and poc(1) as HTML and PDF; and two fixes (a mistyped option was lost
  in the usage text, an ELSIF's position in the debug information).

* Mon Oct 05 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.3.1-1
- Update to 0.3.1: a fix (poc -install-library over a copy an older poc
  wrote said "rebuild it", and could leave old modules' files behind).

* Mon Oct 05 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.3.0-1
- Update to 0.3.0: read-only parameters (x-), which take constants and
  any expression; the runtime modules OutStr and InStr, Out and In on
  strings; and a fix (an imported read-only variable was accepted as a
  VAR argument).

* Sun Oct 04 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.2.0-1
- Update to 0.2.0: record and array literals, structured constants, and
  four fixes (exported external procedures, -check's word size, -strict
  on compiled imports, string literals of any length).

* Sat Oct 03 2026 T. Kurt Bond <tkurtbond@gmail.com> - 0.1.0-1
- First package.
