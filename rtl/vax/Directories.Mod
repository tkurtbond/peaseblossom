MODULE Directories;

  (* PLAN.md Phase 16 step 4 (doc/developer/vax-macro32-backend.md, section
     15, proposal 4): rtl/llvm/Directories.Mod's interface for VAX/VMS, over
     the services rtl/vax/PocRtl.mar calls.

     A directory ends with ":" (a device, or a logical name standing for a
     directory), "]" or ">", and a file's name follows it at once; a list
     of directories, such as POC$IMPORT, is separated by ",", since a
     directory has ":" in it. A directory given without one of those ends
     is taken as a logical name, and ":" added. RMS takes a name of at most
     255 characters; a longer one names nothing here.

     A subdirectory goes inside the brackets ([A] and B give [A.B]), so
     a directory named by a logical name is made complete first
     (FullName): RMS finds nothing through LOG:[.B] or LOG:[B] unless LOG
     is a rooted logical name (found on the development system,
     2026-10-12).

     Library item 9 step 2 (2026-12-16): every procedure of FileNames
     (rtl/common), in its host form, the syntax argument left out and
     syntax given as the host's; MakePath and SubDirectory (until then
     MakeSubdirectory, a procedure) are such functions, FALSE with path ""
     when the name is not one or does not fit.

     Library item 9 step 4 (2026-12-16): a directory's listing
     (OpenListing, NextEntry, CloseListing), through LIB$FIND_FILE on
     the directory and "*.*" (or "*.*;*"), sorted by name as it gives
     them; a subdirectory is its file, SUB.DIR. *)

  IMPORT SYSTEM, Platform, FileNames;

  CONST
    (* the host's syntax of file names (FileNames) *)
    syntax* = FileNames.vms;
    (* what separates the directories of a list of them *)
    pathSeparator* = ",";

    nameLength = 256; (* a name and its 0X *)

    (* the kinds of a listing's entry (NextEntry): a regular file, a
       directory, a symbolic link (not followed), anything else; VMS gives
       only the first two *)
    regular* = 0; directory* = 1; link* = 2; other* = 3;

    (* a listing's states; a zeroed Listing is closed *)
    listingClosed = 0; listingOpen = 1; listingEnded = 2;

    (* LIB$FIND_FILE's statuses for no more files, and for none at all
       (RMSDEF's RMS$_NMF and RMS$_FNF) *)
    noMoreFiles = 99018; fileNotFound = 98962;

  TYPE
    (* a name's parts, as FileNames splits it (Split) *)
    Span* = FileNames.Span;
    Parts* = FileNames.Parts;

    Name = ARRAY nameLength OF CHAR;
    (* a search for the files a pattern names (StartSearch, NextFile),
       LIB$FIND_FILE's context *)
    Search* = RECORD
      context: SYSTEM.INT32
    END;

    (* the entries of a directory, one at a time (OpenListing, NextEntry,
       CloseListing): LIB$FIND_FILE's context and the pattern it searches,
       whether the listing is open, whether it gives every version, the
       entry found but not yet given (OpenListing finds the first), and
       whether an entry was passed over or the search failed *)
    Listing* = RECORD
      context: SYSTEM.INT32;
      state, patternLength: INTEGER;
      allVersions, pending, failed: BOOLEAN;
      pattern, found: Name
    END;

  VAR
    given: Name; (* the name given to a service *)

  (* the status of RMS's $PARSE of the name, which looks its directory up,
     and of LIB$CREATE_DIR's making it *)
  PROCEDURE ["VMS"] POC_PARSE(VAR name: Name; length: INTEGER): INTEGER;
  PROCEDURE ["VMS"] POC_CREATE_DIRECTORY(VAR name: Name; length: INTEGER): INTEGER;
  (* the name parsed with NAM$M_NOCONCEAL, its expanded string in value
     (FullName); its length, or -1 *)
  PROCEDURE ["VMS"] POC_FULL_NAME(VAR name: Name; length: INTEGER; VAR value: Name; size: INTEGER): INTEGER;
  (* LIB$FIND_FILE's next file, blank-padded to size, and its status;
     LIB$FIND_FILE_END. A status is a longword, wider than an INTEGER
     under -O2 *)
  PROCEDURE ["VMS"] POC_FIND_FILE(VAR name: Name; length: INTEGER; VAR context: SYSTEM.INT32;
                                  VAR value: Name; size: INTEGER): SYSTEM.INT32;
  PROCEDURE ["VMS"] POC_FIND_FILE_END(VAR context: SYSTEM.INT32): SYSTEM.INT32;

  (* Whether c ends a directory. *)
  PROCEDURE EndsDirectory(c: CHAR): BOOLEAN;
  BEGIN
    RETURN (c = ":") OR (c = "]") OR (c = ">")
  END EndsDirectory;

  (* dir up to its 0X in given, with ":" after it if it does not end a
     directory, and its length in length; FALSE if it is "" or longer than
     RMS takes *)
  PROCEDURE Fill(VAR dir: ARRAY OF CHAR; VAR length: INTEGER): BOOLEAN;
    VAR i: LONGINT;
  BEGIN
    i := 0;
    WHILE (i < LEN(dir)) & (dir[i] # 0X) DO
      IF i = nameLength - 1 THEN RETURN FALSE END;
      given[i] := dir[i]; INC(i)
    END;
    IF i = 0 THEN RETURN FALSE END;
    IF ~EndsDirectory(given[i - 1]) THEN
      IF i = nameLength - 1 THEN RETURN FALSE END;
      given[i] := ":"; INC(i)
    END;
    given[i] := 0X; length := SHORT(i);
    RETURN TRUE
  END Fill;

  (* Where the file's own name starts in path: after its last ":", "]" or
     ">", or 0. *)
  PROCEDURE NameStart*(path: ARRAY OF CHAR): INTEGER;
    VAR i, start: INTEGER;
  BEGIN
    i := 0; start := 0;
    WHILE (i < LEN(path)) & (path[i] # 0X) DO
      IF EndsDirectory(path[i]) THEN start := i + 1 END;
      INC(i)
    END;
    RETURN start
  END NameStart;

  (* ---- Names the system completes ---- *)

  (* The current directory, complete (Platform.CWD: SYS$DISK and the
     default directory), in dir: FALSE with dir "" if it does not fit. *)
  PROCEDURE DefaultDirectory*(VAR dir: ARRAY OF CHAR): BOOLEAN;
    VAR k: LONGINT;
  BEGIN
    IF LEN(dir) = 0 THEN RETURN FALSE END;
    k := 0;
    WHILE (k < LEN(Platform.CWD)) & (Platform.CWD[k] # 0X) DO INC(k) END;
    IF (k = 0) OR (k >= LEN(dir)) THEN dir[0] := 0X; RETURN FALSE END;
    COPY(Platform.CWD, dir);
    RETURN TRUE
  END DefaultDirectory;

  (* The complete name of name, in full: RMS's $PARSE of it against the
     default directory (POC_FULL_NAME), which translates logical names and
     search lists (the first string), fills in the device and directory,
     resolves "[-]" and, asked not to conceal them (NAM$M_NOCONCEAL), gives
     the device and directory a concealed device or rooted logical name
     stands for; the directory must exist. A version is kept as name gives
     it, ";" bare, and left out when it gives none, as the type is when it
     gives neither (library item 9 step 3, decided with the user
     2026-12-16). FALSE with full "" for "", a name RMS cannot parse, or
     one that does not fit. *)
  PROCEDURE FullName*(name: ARRAY OF CHAR; VAR full: ARRAY OF CHAR): BOOLEAN;
    VAR i, length: INTEGER; expanded: Name;
  BEGIN
    IF LEN(full) = 0 THEN RETURN FALSE END;
    full[0] := 0X;
    i := 0;
    WHILE (i < LEN(name)) & (name[i] # 0X) DO
      IF i = nameLength - 1 THEN RETURN FALSE END;
      given[i] := name[i]; INC(i)
    END;
    IF i = 0 THEN RETURN FALSE END;
    given[i] := 0X;
    length := POC_FULL_NAME(given, i, expanded, nameLength - 1);
    IF (length < 0) OR (length >= LEN(full)) THEN RETURN FALSE END;
    i := 0;
    WHILE i < length DO full[i] := expanded[i]; INC(i) END;
    full[i] := 0X;
    RETURN TRUE
  END FullName;

  (* ---- Names in the host's syntax ----

     Each procedure below is FileNames' procedure of the same name with
     syntax as its first argument (doc/research/file-name-operations-
     survey.md, 5.1): see FileNames for what each does. Every one that
     produces a name returns whether it did, and leaves "" when it did
     not, so a name that does not fit is never used cut short. *)

  (* path taken apart into parts *)
  PROCEDURE Split*(path: ARRAY OF CHAR; VAR parts: Parts): BOOLEAN;
  BEGIN
    RETURN FileNames.Split(syntax, path, parts)
  END Split;

  (* the name that starts at text[start] taken apart, and where it ends *)
  PROCEDURE SplitFrom*(text: ARRAY OF CHAR; start: LONGINT; VAR parts: Parts; VAR end: LONGINT): BOOLEAN;
  BEGIN
    RETURN FileNames.SplitFrom(syntax, text, start, parts, end)
  END SplitFrom;

  (* path's node *)
  PROCEDURE NodePart*(path: ARRAY OF CHAR; VAR node: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.NodePart(syntax, path, node)
  END NodePart;

  (* path's node and device *)
  PROCEDURE DevicePart*(path: ARRAY OF CHAR; VAR device: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.DevicePart(syntax, path, device)
  END DevicePart;

  (* path's node, device and directory *)
  PROCEDURE DirectoryPart*(path: ARRAY OF CHAR; VAR dir: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.DirectoryPart(syntax, path, dir)
  END DirectoryPart;

  (* path's name, extension and version *)
  PROCEDURE NamePart*(path: ARRAY OF CHAR; VAR name: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.NamePart(syntax, path, name)
  END NamePart;

  (* path's name alone *)
  PROCEDURE BaseName*(path: ARRAY OF CHAR; VAR base: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.BaseName(syntax, path, base)
  END BaseName;

  (* path's extension, with its dot *)
  PROCEDURE Extension*(path: ARRAY OF CHAR; VAR ext: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.Extension(syntax, path, ext)
  END Extension;

  (* path's version *)
  PROCEDURE Version*(path: ARRAY OF CHAR; VAR version: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.Version(syntax, path, version)
  END Version;

  (* path without its version *)
  PROCEDURE WithoutVersion*(path: ARRAY OF CHAR; VAR result: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.WithoutVersion(syntax, path, result)
  END WithoutVersion;

  (* whether path's extension is ext *)
  PROCEDURE HasExtension*(path, ext: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.HasExtension(syntax, path, ext)
  END HasExtension;

  (* whether path has a device *)
  PROCEDURE HasDevice*(path: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.HasDevice(syntax, path)
  END HasDevice;

  (* whether path's directory starts at a root *)
  PROCEDURE IsRooted*(path: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.IsRooted(syntax, path)
  END IsRooted;

  (* whether path needs nothing filled in to name a file *)
  PROCEDURE IsComplete*(path: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.IsComplete(syntax, path)
  END IsComplete;

  (* whether dir is a root directory *)
  PROCEDURE IsRoot*(dir: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.IsRoot(syntax, dir)
  END IsRoot;

  (* whether path is in directory dir or below it *)
  PROCEDURE IsInDirectory*(dir, path: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.IsInDirectory(syntax, dir, path)
  END IsInDirectory;

  (* whether a and b are the same name *)
  PROCEDURE SameName*(a, b: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.SameName(syntax, a, b)
  END SameName;

  (* whether name is a name and extension the host accepts *)
  PROCEDURE IsValidName*(name: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.IsValidName(syntax, name)
  END IsValidName;

  (* whether device is a device name the host accepts *)
  PROCEDURE IsValidDevice*(device: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.IsValidDevice(syntax, device)
  END IsValidDevice;

  (* the host's null device *)
  PROCEDURE NullDevice*(VAR name: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.NullDevice(syntax, name)
  END NullDevice;

  (* what separates the directories of a list of them: pathSeparator *)
  PROCEDURE ListSeparator*(): CHAR;
  BEGIN
    RETURN FileNames.ListSeparator(syntax)
  END ListSeparator;

  (* name with what it leaves out filled in from defaults *)
  PROCEDURE Merge*(name, defaults: ARRAY OF CHAR; VAR result: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.Merge(syntax, name, defaults, result)
  END Merge;

  (* the file name in the directory dir *)
  PROCEDURE MakePath*(dir, name: ARRAY OF CHAR; VAR path: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.MakePath(syntax, dir, name, path)
  END MakePath;

  (* path relative to the directory dir: MakePath(dir, result) is path *)
  PROCEDURE RelativeName*(path, dir: ARRAY OF CHAR; VAR result: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.RelativeName(syntax, path, dir, result)
  END RelativeName;

  (* the file base with extension ext in the directory dir *)
  PROCEDURE Compose*(dir, base, ext: ARRAY OF CHAR; VAR path: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.Compose(syntax, dir, base, ext, path)
  END Compose;

  (* path with extension ext in place of its own *)
  PROCEDURE ReplaceExtension*(path, ext: ARRAY OF CHAR; VAR result: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.ReplaceExtension(syntax, path, ext, result)
  END ReplaceExtension;

  (* the name of directory name inside the directory dir: "DEV:[A.B]" and
     "C" give "DEV:[A.B.C]", "[]" or "" "[.C]". A dir FileNames cannot
     extend by its text, a logical name or a device ("DUA1:", "SYS$LOGIN:"),
     "[-]", is made complete first (FullName): RMS finds nothing through
     LOG:[.C] unless LOG is a rooted logical name, and "DUA1:" and "C"
     give the default directory's "C" on DUA1 (library item 9 step 3,
     2026-12-16; until then a logical name was translated by GetEnv, and a
     device stood for its top directory, "DUA1:[C]"). *)
  PROCEDURE SubDirectory*(dir, name: ARRAY OF CHAR; VAR result: ARRAY OF CHAR): BOOLEAN;
    VAR full: Name;
  BEGIN
    IF FileNames.SubDirectory(syntax, dir, name, result) THEN RETURN TRUE END;
    IF ~FullName(dir, full) THEN RETURN FALSE END;
    RETURN FileNames.SubDirectory(syntax, full, name, result)
  END SubDirectory;

  (* the name of the file that is directory dir in its parent: a dir whose
     parent is not in its text, "[-]", "[]", "SYS$LOGIN:", is made complete
     first (FullName) *)
  PROCEDURE DirectoryFile*(dir: ARRAY OF CHAR; VAR file: ARRAY OF CHAR): BOOLEAN;
    VAR full: Name;
  BEGIN
    IF FileNames.DirectoryFile(syntax, dir, file) THEN RETURN TRUE END;
    IF ~FullName(dir, full) THEN RETURN FALSE END;
    RETURN FileNames.DirectoryFile(syntax, full, file)
  END DirectoryFile;

  (* the directory whose file in its parent is file *)
  PROCEDURE AsDirectory*(file: ARRAY OF CHAR; VAR dir: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.AsDirectory(syntax, file, dir)
  END AsDirectory;

  (* the directory dir is in, by its text alone *)
  PROCEDURE ParentDirectory*(dir: ARRAY OF CHAR; VAR parent: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.ParentDirectory(syntax, dir, parent)
  END ParentDirectory;

  (* A search for the files a pattern names, through NextFile *)
  PROCEDURE StartSearch*(VAR search: Search);
  BEGIN
    search.context := 0
  END StartSearch;

  (* The next file the pattern names, in name, cut short if name is too
     small: FALSE, the search ended, when there is no other
     (LIB$FIND_FILE, then LIB$FIND_FILE_END). A name is RMS's whole
     specification without its version, DUA1:[A]B.MOD; a pattern without
     a wildcard gives the file it names, if it is there. *)
  PROCEDURE NextFile*(VAR search: Search; pattern: ARRAY OF CHAR; VAR name: ARRAY OF CHAR): BOOLEAN;
    VAR length, i, end: INTEGER; status: SYSTEM.INT32; found: Name;
  BEGIN
    IF LEN(name) = 0 THEN RETURN FALSE END;
    name[0] := 0X;
    IF Fill(pattern, length) THEN
      (* a file's name, not a directory's: without the ":" Fill adds *)
      i := 0; WHILE (i < LEN(pattern)) & (pattern[i] # 0X) DO INC(i) END;
      IF ~EndsDirectory(pattern[i - 1]) THEN DEC(length) END;
      status := POC_FIND_FILE(given, length, search.context, found, nameLength - 1)
    ELSE
      status := 0
    END;
    IF ~ODD(status) THEN
      status := POC_FIND_FILE_END(search.context); search.context := 0;
      RETURN FALSE
    END;
    (* the specification, its blanks and version dropped *)
    i := 0;
    WHILE (i < nameLength - 1) & (found[i] # " ") & (found[i] # ";") DO INC(i) END;
    end := i; i := 0;
    WHILE (i < end) & (i < LEN(name) - 1) DO name[i] := found[i]; INC(i) END;
    name[i] := 0X;
    RETURN TRUE
  END NextFile;

  (* ---- Listing a directory (library item 9 step 4) ----

     The names of the files of a directory, one at a time, as LIB$FIND_FILE
     finds them: sorted by name, in capitals, each name with its type
     ("ALPHA.MOD", "SUB.DIR"), and with all versions its version, the
     newest first ("ALPHA.MOD;2", "ALPHA.MOD;1"). A file of type .DIR and
     version 1 is a directory, any other a regular file. A Listing not
     closed keeps LIB$FIND_FILE's context. *)

  (* The listing closed (LIB$FIND_FILE_END): nothing for one that is
     closed already, or a zeroed one. *)
  PROCEDURE CloseListing*(VAR listing: Listing);
    VAR status: SYSTEM.INT32;
  BEGIN
    IF listing.context # 0 THEN status := POC_FIND_FILE_END(listing.context) END;
    listing.context := 0; listing.state := listingClosed; listing.pending := FALSE
  END CloseListing;

  (* Opens a listing of dir, as OpenListing and OpenListingAllVersions say,
     the pattern dir followed by ending. *)
  PROCEDURE Open(VAR listing: Listing; VAR dir: ARRAY OF CHAR; ending: ARRAY OF CHAR): BOOLEAN;
    VAR parts: Parts; i, k: INTEGER; status: SYSTEM.INT32;
  BEGIN
    CloseListing(listing);
    listing.failed := FALSE;
    listing.allVersions := FALSE;
    IF ~FileNames.Split(syntax, dir, parts) THEN RETURN FALSE END;
    IF parts.name.start # parts.name.end THEN
      (* a directory's file, LIB.DIR *)
      IF ~FileNames.AsDirectory(syntax, dir, listing.pattern) THEN RETURN FALSE END
    ELSIF parts.extension.start # parts.extension.end THEN
      RETURN FALSE
    ELSIF parts.version.start # parts.version.end THEN
      RETURN FALSE
    ELSE
      (* a directory, a device or logical name with ":", or "" *)
      i := 0;
      WHILE (i < LEN(dir)) & (dir[i] # 0X) DO
        IF i = nameLength - 1 THEN RETURN FALSE END;
        listing.pattern[i] := dir[i]; INC(i)
      END;
      listing.pattern[i] := 0X
    END;
    i := 0;
    WHILE listing.pattern[i] # 0X DO INC(i) END;
    k := 0;
    WHILE ending[k] # 0X DO
      IF i = nameLength - 1 THEN RETURN FALSE END;
      listing.pattern[i] := ending[k]; INC(i); INC(k)
    END;
    listing.pattern[i] := 0X; listing.patternLength := i;
    status := POC_FIND_FILE(listing.pattern, listing.patternLength, listing.context,
                            listing.found, nameLength - 1);
    IF ODD(status) THEN
      listing.pending := TRUE; listing.state := listingOpen
    ELSIF (status = fileNotFound) OR (status = noMoreFiles) THEN
      (* an empty directory *)
      status := POC_FIND_FILE_END(listing.context); listing.context := 0;
      listing.state := listingEnded
    ELSE
      CloseListing(listing);
      RETURN FALSE
    END;
    RETURN TRUE
  END Open;

  (* Opens a listing of the directory dir after closing listing if it is
     open: a directory ("[.LIB]", "DUA1:[X]"), a device or logical name
     with its ":" ("SYS$LOGIN:"), a directory's file ("LIB.DIR"), or "" the
     current directory. FALSE for any other name, a bare "LIB" or
     "SYS$LOGIN" among them, and for a directory that is not there or
     cannot be read. An empty directory opens, and its first NextEntry is
     FALSE. Each file is given once, without its version (LIB$FIND_FILE of
     dir followed by "*.*"). *)
  PROCEDURE OpenListing*(VAR listing: Listing; dir: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN Open(listing, dir, "*.*")
  END OpenListing;

  (* OpenListing, but each version of each file is given, with its
     version, the newest first (dir followed by "*.*;*"). *)
  PROCEDURE OpenListingAllVersions*(VAR listing: Listing; dir: ARRAY OF CHAR): BOOLEAN;
    VAR opened: BOOLEAN;
  BEGIN
    opened := Open(listing, dir, "*.*;*");
    listing.allVersions := TRUE;
    RETURN opened
  END OpenListingAllVersions;

  (* The listing's next entry, its name alone in name and its kind
     (regular or directory) in kind: FALSE, name "", at the end, and ever
     after until it is opened again. An entry whose name does not fit in
     name is passed over, and a search that fails ends the listing; either
     makes ListingFailed TRUE. *)
  PROCEDURE NextEntry*(VAR listing: Listing; VAR name: ARRAY OF CHAR; VAR kind: INTEGER): BOOLEAN;
    VAR i, start, dot, semicolon, end: INTEGER; status: SYSTEM.INT32;
  BEGIN
    IF LEN(name) = 0 THEN listing.failed := TRUE; RETURN FALSE END;
    name[0] := 0X;
    LOOP
      IF listing.state # listingOpen THEN RETURN FALSE END;
      IF ~listing.pending THEN
        status := POC_FIND_FILE(listing.pattern, listing.patternLength, listing.context,
                                listing.found, nameLength - 1);
        IF ~ODD(status) THEN
          IF status # noMoreFiles THEN listing.failed := TRUE END;
          status := POC_FIND_FILE_END(listing.context); listing.context := 0;
          listing.state := listingEnded;
          RETURN FALSE
        END
      END;
      listing.pending := FALSE;
      (* the specification's name, type and version: after its directory,
         up to its blanks *)
      i := 0; start := 0; dot := -1; semicolon := -1;
      WHILE (i < nameLength - 1) & (listing.found[i] # " ") DO
        IF EndsDirectory(listing.found[i]) THEN
          start := i + 1; dot := -1; semicolon := -1
        ELSIF listing.found[i] = "." THEN
          IF dot < 0 THEN dot := i END
        ELSIF listing.found[i] = ";" THEN
          semicolon := i
        END;
        INC(i)
      END;
      end := i;
      IF semicolon < 0 THEN semicolon := end END;
      kind := regular;
      IF (dot >= 0) & (semicolon - dot = 4) & (end - semicolon = 2) THEN
        IF (listing.found[dot + 1] = "D") & (listing.found[dot + 2] = "I") & (listing.found[dot + 3] = "R")
           & (listing.found[semicolon + 1] = "1") THEN
          kind := directory
        END
      END;
      IF ~listing.allVersions THEN end := semicolon END;
      IF end - start < LEN(name) THEN
        i := 0;
        WHILE start < end DO name[i] := listing.found[start]; INC(i); INC(start) END;
        name[i] := 0X;
        RETURN TRUE
      END;
      listing.failed := TRUE
    END
  END NextEntry;

  (* Whether an entry of the listing was passed over, its name too long
     for NextEntry's name, or the search failed, since it was opened. *)
  PROCEDURE ListingFailed*(VAR listing: Listing): BOOLEAN;
  BEGIN
    RETURN listing.failed
  END ListingFailed;

  (* Whether dir names a directory that exists: RMS parses it, which looks
     the directory up ($PARSE, with no file name). *)
  PROCEDURE IsDirectory*(dir: ARRAY OF CHAR): BOOLEAN;
    VAR length: INTEGER;
  BEGIN
    RETURN Fill(dir, length) & ODD(POC_PARSE(given, length))
  END IsDirectory;

  (* Makes the directory dir and those it is in that are missing
     (LIB$CREATE_DIR); whether dir is a directory afterwards. *)
  PROCEDURE MakeDirectory*(dir: ARRAY OF CHAR): BOOLEAN;
    VAR length: INTEGER;
  BEGIN
    RETURN Fill(dir, length) & ODD(POC_CREATE_DIRECTORY(given, length))
  END MakeDirectory;

END Directories.
