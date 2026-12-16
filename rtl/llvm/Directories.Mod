MODULE Directories;

  (* PLAN.md Phase 16 step 4 (doc/developer/vax-macro32-backend.md, section
     15, proposal 4): directories, and the names of the files in them, the
     same way on Unix and on VAX/VMS, through which poc's own source names
     its files for either; rtl/vax/Directories.Mod has the same interface.
     voc has no such module: rtl/voc/Directories.Mod is this one over voc's
     Platform, for the poc voc builds.

     On Unix a directory and a file's name in it are joined with "/", and
     a list of directories, such as POC_IMPORT_PATH, is separated by ":".
     IsDirectory and MakeDirectory are in Directories.c beside this file,
     compiled by clang from the system's own headers, as Platform.c is.

     A string handed to C must end in 0X within its array; one that does
     not names nothing: IsDirectory and MakeDirectory return FALSE.

     Library item 9 step 2 (2026-12-16): every procedure of FileNames
     (rtl/common), in its host form, the syntax argument left out and
     syntax given as the host's; MakePath and SubDirectory (until then
     MakeSubdirectory, a procedure) are such functions, FALSE with path ""
     when the name is not one or does not fit. *)

  IMPORT SYSTEM, FileNames;

  CONST
    (* the host's syntax of file names (FileNames) *)
    syntax* = FileNames.unix;
    (* what separates the directories of a list of them *)
    pathSeparator* = ":";

  TYPE
    (* a name's parts, as FileNames splits it (Split) *)
    Span* = FileNames.Span;
    Parts* = FileNames.Parts;

    (* a search for the files a pattern names (StartSearch, NextFile) *)
    Search* = RECORD
      context: INTEGER
    END;

  PROCEDURE ["C", "Directories.-is-directory"] CIsDirectory(name: SYSTEM.ADDRESS): SYSTEM.INT32;
  PROCEDURE ["C", "Directories.-make"] CMake(name: SYSTEM.ADDRESS): SYSTEM.INT32;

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

END Directories.
