MODULE Directories;

  (* PLAN.md Phase 16 step 4 (doc/developer/vax-macro32-backend.md, section
     15, proposal 4): directories, and the names of the files in them, the
     same way on Unix and on VAX/VMS, through which poc's own source names
     its files for either; rtl/vax/Directories.Mod has the same interface.
     voc has no such module: rtl/voc/Directories.Mod is this one over voc's
     Platform, for the poc voc builds.

     On Unix a directory and a file's name in it are joined with "/", and
     a list of directories, such as POC_IMPORT_PATH, is separated by ":".
     IsDirectory, MakeDirectory and FullName's realpath are in Directories.c
     beside this file,
     compiled by clang from the system's own headers, as Platform.c is.

     A string handed to C must end in 0X within its array; one that does
     not names nothing: IsDirectory and MakeDirectory return FALSE.

     Library item 9 step 2 (2026-12-16): every procedure of FileNames
     (rtl/common), in its host form, the syntax argument left out and
     syntax given as the host's; MakePath and SubDirectory (until then
     MakeSubdirectory, a procedure) are such functions, FALSE with path ""
     when the name is not one or does not fit.

     Library item 9 step 4 (2026-12-16): a directory's listing
     (OpenListing, NextEntry, CloseListing), through opendir, readdir and
     closedir in Directories.c; an entry's kind comes from d_type, or
     from fstatat when the file system does not give it. *)

  IMPORT SYSTEM, Platform, FileNames;

  CONST
    (* the host's syntax of file names (FileNames) *)
    syntax* = FileNames.unix;
    (* what separates the directories of a list of them *)
    pathSeparator* = ":";

    (* the kinds of a listing's entry (NextEntry): a regular file, a
       directory, a symbolic link (not followed), anything else *)
    regular* = 0; directory* = 1; link* = 2; other* = 3;

    (* a listing's states; a zeroed Listing is closed *)
    listingClosed = 0; listingOpen = 1; listingEnded = 2;

  TYPE
    (* a name's parts, as FileNames splits it (Split) *)
    Span* = FileNames.Span;
    Parts* = FileNames.Parts;

    (* a search for the files a pattern names (StartSearch, NextFile) *)
    Search* = RECORD
      context: INTEGER
    END;

    (* the entries of a directory, one at a time (OpenListing, NextEntry,
       CloseListing): its DIR (Directories.c), whether it is open, and
       whether an entry was passed over or reading failed *)
    Listing* = RECORD
      handle: SYSTEM.ADDRESS;
      state: INTEGER;
      failed: BOOLEAN
    END;

  PROCEDURE ["C", "Directories.-is-directory"] CIsDirectory(name: SYSTEM.ADDRESS): SYSTEM.INT32;
  PROCEDURE ["C", "Directories.-make"] CMake(name: SYSTEM.ADDRESS): SYSTEM.INT32;
  PROCEDURE ["C", "Directories.-real-path"] CRealPath(name, result, size: SYSTEM.ADDRESS): SYSTEM.INT32;
  PROCEDURE ["C", "Directories.-open-listing"] COpenListing(name: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
  PROCEDURE ["C", "Directories.-next-entry"] CNextEntry(dir, name, size, kind: SYSTEM.ADDRESS): SYSTEM.INT32;
  PROCEDURE ["C", "Directories.-close-listing"] CCloseListing(dir: SYSTEM.ADDRESS);

  (* Whether s has a terminating 0X inside its array. *)
  PROCEDURE Terminated(VAR s: ARRAY OF CHAR): BOOLEAN;
    VAR k: LONGINT;
  BEGIN
    k := 0;
    WHILE (k < LEN(s)) & (s[k] # 0X) DO INC(k) END;
    RETURN k < LEN(s)
  END Terminated;

  (* Where the file's own name starts in path: after its last "/", or 0. *)
  PROCEDURE NameStart*(path: ARRAY OF CHAR): INTEGER;
    VAR i, start: INTEGER;
  BEGIN
    i := 0; start := 0;
    WHILE (i < LEN(path)) & (path[i] # 0X) DO
      IF path[i] = "/" THEN start := i + 1 END;
      INC(i)
    END;
    RETURN start
  END NameStart;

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

  (* the name of directory name inside the directory dir: "a/b" and "c"
     give "a/b/c/" *)
  PROCEDURE SubDirectory*(dir, name: ARRAY OF CHAR; VAR result: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.SubDirectory(syntax, dir, name, result)
  END SubDirectory;

  (* the name of the file that is directory dir in its parent *)
  PROCEDURE DirectoryFile*(dir: ARRAY OF CHAR; VAR file: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN FileNames.DirectoryFile(syntax, dir, file)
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

  (* ---- Names the system completes ---- *)

  (* The current directory, complete (Platform.CWD), in dir: FALSE with
     dir "" if the system cannot say or it does not fit. *)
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

  (* source's components added to result[0..k), each after a "/": an empty
     one and "." left out, ".." taking out the one before it, if any;
     FALSE if the result would not fit with its 0X *)
  PROCEDURE AddComponents(source: ARRAY OF CHAR; VAR result: ARRAY OF CHAR; VAR k: LONGINT): BOOLEAN;
    VAR i, start: LONGINT;
  BEGIN
    i := 0;
    WHILE (i < LEN(source)) & (source[i] # 0X) DO
      WHILE (i < LEN(source)) & (source[i] = "/") DO INC(i) END;
      start := i;
      WHILE (i < LEN(source)) & (source[i] # 0X) & (source[i] # "/") DO INC(i) END;
      IF (i - start = 1) & (source[start] = ".") THEN
        (* the directory itself *)
      ELSIF (i - start = 2) & (source[start] = ".") & (source[start + 1] = ".") THEN
        WHILE (k > 0) & (result[k - 1] # "/") DO DEC(k) END;
        IF k > 0 THEN DEC(k) END
      ELSIF i > start THEN
        IF k + 1 + (i - start) >= LEN(result) THEN RETURN FALSE END;
        result[k] := "/"; INC(k);
        WHILE start < i DO result[k] := source[start]; INC(k); INC(start) END
      END
    END;
    RETURN TRUE
  END AddComponents;

  (* FullName's result for name, in full: what realpath put there, its
     length k, with its symbolic links, "." and ".." resolved; or, when
     realpath could not resolve name (it is not there, for one; k is -1),
     name by its text alone, joined to the current directory if it is
     relative, with "." and ".." taken out (library item 9 step 3,
     decided with the user 2026-12-16). A name that ends in "/" keeps it.
     FALSE with full "" if it does not fit. *)
  PROCEDURE Complete(VAR name, full: ARRAY OF CHAR; k: LONGINT): BOOLEAN;
    VAR n: LONGINT;
  BEGIN
    IF k < 0 THEN
      k := 0;
      IF name[0] # "/" THEN
        IF (Platform.CWD[0] = 0X) OR ~AddComponents(Platform.CWD, full, k) THEN
          full[0] := 0X; RETURN FALSE
        END
      END;
      IF ~AddComponents(name, full, k) THEN full[0] := 0X; RETURN FALSE END;
      IF k = 0 THEN
        IF LEN(full) < 2 THEN full[0] := 0X; RETURN FALSE END;
        full[0] := "/"; k := 1
      END;
      full[k] := 0X
    END;
    n := 0;
    WHILE name[n] # 0X DO INC(n) END;
    IF (name[n - 1] = "/") & (full[k - 1] # "/") THEN
      IF k + 1 >= LEN(full) THEN full[0] := 0X; RETURN FALSE END;
      full[k] := "/"; full[k + 1] := 0X
    END;
    RETURN TRUE
  END Complete;

  (* The complete name of name, in full: realpath's (Directories.c), or name's
     own text made complete when it cannot be resolved (Complete). FALSE
     with full "" for "", or a name that does not fit. *)
  PROCEDURE FullName*(name: ARRAY OF CHAR; VAR full: ARRAY OF CHAR): BOOLEAN;
    VAR k: SYSTEM.INT32;
  BEGIN
    IF LEN(full) = 0 THEN RETURN FALSE END;
    full[0] := 0X;
    IF ~Terminated(name) OR (name[0] = 0X) THEN RETURN FALSE END;
    k := CRealPath(SYSTEM.ADR(name), SYSTEM.ADR(full), SYSTEM.VAL(SYSTEM.ADDRESS, LEN(full)));
    IF k = -2 THEN full[0] := 0X; RETURN FALSE END;
    RETURN Complete(name, full, k)
  END FullName;

  (* A search for the files a pattern names, through NextFile *)
  PROCEDURE StartSearch*(VAR search: Search);
  BEGIN
    search.context := 0
  END StartSearch;

  (* The next file the pattern names, in name: FALSE, the search ended,
     when there is no other. On Unix, where the shell expands a pattern,
     the pattern itself, once. *)
  PROCEDURE NextFile*(VAR search: Search; pattern: ARRAY OF CHAR; VAR name: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    IF search.context # 0 THEN search.context := 0; RETURN FALSE END;
    COPY(pattern, name); search.context := 1;
    RETURN TRUE
  END NextFile;

  (* Whether dir names a directory that exists. *)
  PROCEDURE IsDirectory*(dir: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN Terminated(dir) & (CIsDirectory(SYSTEM.ADR(dir)) # 0)
  END IsDirectory;

  (* Makes the directory dir and those it is in that are missing, as mkdir
     -p does; whether dir is a directory afterwards. *)
  PROCEDURE MakeDirectory*(dir: ARRAY OF CHAR): BOOLEAN;
    VAR k: LONGINT; e: SYSTEM.INT32;
  BEGIN
    IF ~Terminated(dir) THEN RETURN FALSE END;
    (* each directory on the way, ended where its "/" is; one that is
       there already fails, which does not matter *)
    k := 1;
    WHILE dir[k - 1] # 0X DO
      IF dir[k] = "/" THEN
        dir[k] := 0X; e := CMake(SYSTEM.ADR(dir)); dir[k] := "/"
      END;
      INC(k)
    END;
    e := CMake(SYSTEM.ADR(dir));
    RETURN CIsDirectory(SYSTEM.ADR(dir)) # 0
  END MakeDirectory;

  (* ---- Listing a directory (library item 9 step 4) ----

     The names of the entries of a directory, one at a time, in the order
     the system gives them, "." and ".." left out: opendir, readdir and
     closedir (Directories.c), the kind of each from its d_type, or
     fstatat's when the file system does not say, a symbolic link not
     followed. A Listing not closed keeps its directory open. *)

  (* The listing closed: nothing for one that is closed already, or a
     zeroed one. *)
  PROCEDURE CloseListing*(VAR listing: Listing);
  BEGIN
    IF listing.state # listingClosed THEN CCloseListing(listing.handle) END;
    listing.handle := 0; listing.state := listingClosed
  END CloseListing;

  (* Opens a listing of the directory dir, "" the current one, after
     closing listing if it is open: FALSE if dir is not there, is not a
     directory, or cannot be read. An empty directory opens, and its first
     NextEntry is FALSE. *)
  PROCEDURE OpenListing*(VAR listing: Listing; dir: ARRAY OF CHAR): BOOLEAN;
    VAR current: ARRAY 2 OF CHAR; handle: SYSTEM.ADDRESS;
  BEGIN
    CloseListing(listing);
    listing.failed := FALSE;
    IF ~Terminated(dir) THEN RETURN FALSE END;
    IF dir[0] = 0X THEN
      current := "."; handle := COpenListing(SYSTEM.ADR(current))
    ELSE
      handle := COpenListing(SYSTEM.ADR(dir))
    END;
    IF handle = 0 THEN RETURN FALSE END;
    listing.handle := handle; listing.state := listingOpen;
    RETURN TRUE
  END OpenListing;

  (* OpenListing: Unix keeps no versions of a file. *)
  PROCEDURE OpenListingAllVersions*(VAR listing: Listing; dir: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN OpenListing(listing, dir)
  END OpenListingAllVersions;

  (* The listing's next entry, its name alone in name and its kind
     (regular, directory, link, other) in kind: FALSE, name "", at the end,
     and ever after until it is opened again. An entry whose name does not
     fit in name is passed over, and a read that fails ends the listing;
     either makes ListingFailed TRUE. *)
  PROCEDURE NextEntry*(VAR listing: Listing; VAR name: ARRAY OF CHAR; VAR kind: INTEGER): BOOLEAN;
    VAR result, entryKind: SYSTEM.INT32;
  BEGIN
    IF LEN(name) = 0 THEN listing.failed := TRUE; RETURN FALSE END;
    name[0] := 0X;
    LOOP
      IF listing.state # listingOpen THEN RETURN FALSE END;
      result := CNextEntry(listing.handle, SYSTEM.ADR(name), SYSTEM.VAL(SYSTEM.ADDRESS, LEN(name)),
                           SYSTEM.ADR(entryKind));
      IF result = 1 THEN
        IF entryKind = 0 THEN kind := regular
        ELSIF entryKind = 1 THEN kind := directory
        ELSIF entryKind = 2 THEN kind := link
        ELSE kind := other
        END;
        RETURN TRUE
      ELSIF result = -2 THEN
        listing.failed := TRUE
      ELSE
        IF result # 0 THEN listing.failed := TRUE END;
        listing.state := listingEnded
      END
    END
  END NextEntry;

  (* Whether an entry of the listing was passed over, its name too long
     for NextEntry's name, or reading the directory failed, since it was
     opened. *)
  PROCEDURE ListingFailed*(VAR listing: Listing): BOOLEAN;
  BEGIN
    RETURN listing.failed
  END ListingFailed;

END Directories.
