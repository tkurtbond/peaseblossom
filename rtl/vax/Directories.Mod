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
     when the name is not one or does not fit. *)

  IMPORT SYSTEM, Platform, FileNames;

  CONST
    (* the host's syntax of file names (FileNames) *)
    syntax* = FileNames.vms;
    (* what separates the directories of a list of them *)
    pathSeparator* = ",";

    nameLength = 256; (* a name and its 0X *)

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
     LIB$FIND_FILE_END *)
  PROCEDURE ["VMS"] POC_FIND_FILE(VAR name: Name; length: INTEGER; VAR context: SYSTEM.INT32;
                                  VAR value: Name; size: INTEGER): INTEGER;
  PROCEDURE ["VMS"] POC_FIND_FILE_END(VAR context: SYSTEM.INT32): INTEGER;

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
    VAR length, status, i, end: INTEGER; found: Name;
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
