MODULE Directories;

  (* PLAN.md Phase 16 step 4: voc's version of rtl/llvm/Directories.Mod,
     with the same interface, over voc's Platform module, which has no such
     procedures. Stage 0 (tools/bootstrap/stage0) compiles it with poc's own
     source, as it does FileDescriptorOutput. IsDirectory changes to the
     directory and back, and MakeDirectory runs mkdir -p, as poc's source
     did before it had this module. FileNames' host forms (library item 9
     step 2) are here too, over rtl/common/FileNames.Mod, which Stage 0
     compiles first, and FullName (step 3) calls realpath(3) through one
     of voc's C procedures (survey decision 13). The listing (step 4) is
     opendir, readdir, closedir and fstatat through more of them. *)

  IMPORT SYSTEM, Platform, FileNames;

  CONST
    (* the host's syntax of file names (FileNames) *)
    syntax* = FileNames.unix;
    (* what separates the directories of a list of them *)
    pathSeparator* = ":";

    (* the kinds of a listing's entry (NextEntry) *)
    regular* = 0; directory* = 1; link* = 2; other* = 3;

    (* a listing's states *)
    listingClosed = 0; listingOpen = 1; listingEnded = 2;

  TYPE
    (* a name's parts, as FileNames splits it (Split) *)
    Span* = FileNames.Span;
    Parts* = FileNames.Parts;

    (* a search for the files a pattern names (StartSearch, NextFile) *)
    Search* = RECORD
      context: INTEGER
    END;

    (* the entries of a directory, one at a time (OpenListing) *)
    Listing* = RECORD
      handle: SYSTEM.ADDRESS;
      state: INTEGER;
      failed: BOOLEAN
    END;

  PROCEDURE -AincludeStdlib '#include <stdlib.h>';
  (* realpath(3), resolved at least PATH_MAX long *)
  PROCEDURE -realpath(VAR name, resolved: ARRAY OF CHAR): SYSTEM.PTR "realpath((char*)name, (char*)resolved)";

  PROCEDURE -AincludeDirent '#include <dirent.h>';
  PROCEDURE -AincludeErrno '#include <errno.h>';
  PROCEDURE -AincludeFcntl '#include <fcntl.h>';
  PROCEDURE -AincludeStat '#include <sys/stat.h>';
  PROCEDURE -opendir(VAR name: ARRAY OF CHAR): SYSTEM.ADDRESS "(ADDRESS)opendir((char*)name)";
  PROCEDURE -readdir(dir: SYSTEM.ADDRESS): SYSTEM.ADDRESS "(ADDRESS)readdir((DIR*)dir)";
  PROCEDURE -closedir(dir: SYSTEM.ADDRESS) "closedir((DIR*)dir)";
  PROCEDURE -clearErrno "errno = 0";
  PROCEDURE -errno(): INTEGER "errno";
  PROCEDURE -entryName(entry: SYSTEM.ADDRESS): SYSTEM.ADDRESS "(ADDRESS)((struct dirent*)entry)->d_name";
  PROCEDURE -entryType(entry: SYSTEM.ADDRESS): INTEGER "(INT32)((struct dirent*)entry)->d_type";
  PROCEDURE -typeRegular(): INTEGER "DT_REG";
  PROCEDURE -typeDirectory(): INTEGER "DT_DIR";
  PROCEDURE -typeLink(): INTEGER "DT_LNK";
  PROCEDURE -typeUnknown(): INTEGER "DT_UNKNOWN";
  (* the kind of the entry name of the directory dir, a link not followed:
     a statement expression (gcc's and clang's), as a voc C procedure is a
     macro *)
  PROCEDURE -kindAt(dir, name: SYSTEM.ADDRESS): INTEGER "({ struct stat s_; fstatat(dirfd((DIR*)dir), (char*)name, &s_, AT_SYMLINK_NOFOLLOW) != 0 ? 3 : S_ISREG(s_.st_mode) ? 0 : S_ISDIR(s_.st_mode) ? 1 : S_ISLNK(s_.st_mode) ? 2 : 3; })";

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

  (* The complete name of name, in full: realpath's (realpath(3)), or name's
     own text made complete when it cannot be resolved (Complete). FALSE
     with full "" for "", or a name that does not fit. *)
  PROCEDURE FullName*(name: ARRAY OF CHAR; VAR full: ARRAY OF CHAR): BOOLEAN;
    VAR resolved: ARRAY 8192 OF CHAR; k: LONGINT;
  BEGIN
    IF LEN(full) = 0 THEN RETURN FALSE END;
    full[0] := 0X;
    k := 0;
    WHILE (k < LEN(name)) & (name[k] # 0X) DO INC(k) END;
    IF (k = 0) OR (k = LEN(name)) THEN RETURN FALSE END;
    IF realpath(name, resolved) = NIL THEN
      k := -1
    ELSE
      k := 0;
      WHILE resolved[k] # 0X DO INC(k) END;
      IF k >= LEN(full) THEN RETURN FALSE END;
      COPY(resolved, full)
    END;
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

  (* Whether dir names a directory that exists: whether the process can
     change to it, which it then changes back from. *)
  PROCEDURE IsDirectory*(dir: ARRAY OF CHAR): BOOLEAN;
    VAR saved: ARRAY 256 OF CHAR; ok: BOOLEAN; e: Platform.ErrorCode;
  BEGIN
    COPY(Platform.CWD, saved);
    ok := Platform.Chdir(dir) = 0;
    IF ok THEN e := Platform.Chdir(saved) END;
    RETURN ok
  END IsDirectory;

  (* Makes the directory dir and those it is in that are missing, by mkdir
     -p, given dir in single quotes; whether dir is a directory
     afterwards. mkdir's own message is discarded: the caller words its
     own, as each system words mkdir's differently. *)
  PROCEDURE MakeDirectory*(dir: ARRAY OF CHAR): BOOLEAN;
    VAR command: ARRAY 1100 OF CHAR; suffix: ARRAY 14 OF CHAR; i, k: LONGINT; status: INTEGER;
  BEGIN
    command := "mkdir -p '"; k := 10; i := 0;
    WHILE (i < LEN(dir)) & (dir[i] # 0X) & (k < LEN(command) - 18) DO
      IF dir[i] = "'" THEN (* ' ends the quotes, \' is one, ' starts them again *)
        command[k] := "'"; command[k + 1] := "\"; command[k + 2] := "'"; command[k + 3] := "'"; INC(k, 4)
      ELSE command[k] := dir[i]; INC(k)
      END;
      INC(i)
    END;
    suffix := "' 2>/dev/null"; i := 0;
    WHILE suffix[i] # 0X DO command[k] := suffix[i]; INC(k); INC(i) END;
    command[k] := 0X;
    status := Platform.System(command);
    RETURN IsDirectory(dir)
  END MakeDirectory;

  (* ---- Listing a directory (library item 9 step 4) ----

     rtl/llvm/Directories.Mod's. voc does not zero a procedure's
     variables, so OpenListing cannot tell an open listing from a new one,
     and does not close it: close every listing it opened. *)

  (* The listing closed, if it is open. *)
  PROCEDURE CloseListing*(VAR listing: Listing);
  BEGIN
    IF listing.state # listingClosed THEN closedir(listing.handle) END;
    listing.handle := 0; listing.state := listingClosed
  END CloseListing;

  (* Opens a listing of the directory dir, "" the current one: FALSE if
     dir is not there, is not a directory, or cannot be read. *)
  PROCEDURE OpenListing*(VAR listing: Listing; dir: ARRAY OF CHAR): BOOLEAN;
    VAR current: ARRAY 2 OF CHAR;
  BEGIN
    listing.failed := FALSE;
    IF dir[0] = 0X THEN
      current := "."; listing.handle := opendir(current)
    ELSE
      listing.handle := opendir(dir)
    END;
    IF listing.handle = 0 THEN listing.state := listingClosed; RETURN FALSE END;
    listing.state := listingOpen;
    RETURN TRUE
  END OpenListing;

  (* OpenListing: Unix keeps no versions of a file. *)
  PROCEDURE OpenListingAllVersions*(VAR listing: Listing; dir: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN OpenListing(listing, dir)
  END OpenListingAllVersions;

  (* The listing's next entry, but "." and "..", its name in name and its
     kind in kind: FALSE, name "", at the end. *)
  PROCEDURE NextEntry*(VAR listing: Listing; VAR name: ARRAY OF CHAR; VAR kind: INTEGER): BOOLEAN;
    VAR entry, address: SYSTEM.ADDRESS; type, i: INTEGER; c: CHAR;
  BEGIN
    IF LEN(name) = 0 THEN listing.failed := TRUE; RETURN FALSE END;
    name[0] := 0X;
    LOOP
      IF listing.state # listingOpen THEN RETURN FALSE END;
      clearErrno;
      entry := readdir(listing.handle);
      IF entry = 0 THEN
        IF errno() # 0 THEN listing.failed := TRUE END;
        listing.state := listingEnded;
        RETURN FALSE
      END;
      address := entryName(entry);
      i := 0;
      SYSTEM.GET(address, c);
      WHILE (c # 0X) & (i < LEN(name) - 1) DO
        name[i] := c; INC(i); SYSTEM.GET(address + i, c)
      END;
      name[i] := 0X;
      IF c # 0X THEN
        listing.failed := TRUE; name[0] := 0X
      ELSIF (name = ".") OR (name = "..") THEN
        name[0] := 0X
      ELSE
        type := entryType(entry);
        IF type = typeRegular() THEN kind := regular
        ELSIF type = typeDirectory() THEN kind := directory
        ELSIF type = typeLink() THEN kind := link
        ELSIF type = typeUnknown() THEN kind := kindAt(listing.handle, address)
        ELSE kind := other
        END;
        RETURN TRUE
      END
    END
  END NextEntry;

  (* Whether an entry was passed over, its name too long, or reading the
     directory failed. *)
  PROCEDURE ListingFailed*(VAR listing: Listing): BOOLEAN;
  BEGIN
    RETURN listing.failed
  END ListingFailed;

END Directories.
