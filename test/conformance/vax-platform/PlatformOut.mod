MODULE PlatformOut;
  (* PLAN.md Phase 16 step 4 (doc/developer/vax-macro32-backend.md, section
     15, proposals 3 to 8): Platform's and Directories' procedures, on the
     names the command line gives, which differ between Unix and VMS: 1 a directory
     there is, 2 one there is not, 3 one to make, two levels below one
     there is not yet, 4 a variable or logical name. A file doomed.tmp is
     there to be deleted. SubDirectory (MakeSubdirectory until library
     item 9 step 2, 2026-12-16, which made it and MakePath functions,
     FALSE with "" when the result does not fit) and NameStart (Phase 17
     step 1) on names of both systems: on VMS, a name it cannot extend by
     its text is made complete (FullName, since step 3), so "lib", "DISK:"
     and a search list whose first directory is not there give FALSE; and
     the files patterns name (NextFile), which on Unix is each pattern
     itself. FullName, DefaultDirectory and DirectoryFile (library item 9
     step 3, 2026-12-16), each name printed with the default directory
     as <cwd>, so the output is the same wherever the fixture is. *)
  IMPORT Platform, Directories, Modules, Out;
  VAR dir, missing, made, name, path, value: ARRAY 256 OF CHAR; s: ARRAY 8 OF CHAR;
    ok: BOOLEAN;

  PROCEDURE Bool(text: ARRAY OF CHAR; b: BOOLEAN);
  BEGIN
    Out.String(text); IF b THEN Out.String(" TRUE") ELSE Out.String(" FALSE") END; Out.Ln
  END Bool;

  PROCEDURE Sub(dir: ARRAY OF CHAR);
  BEGIN
    ok := Directories.SubDirectory(dir, "sub", path);
    Out.String("subdirectory ["); Out.String(path); Out.String("]"); IF ~ok THEN Out.String(" FALSE") END; Out.Ln
  END Sub;

  (* full, its default directory, if it starts with it, as <cwd> *)
  PROCEDURE Shown(full: ARRAY OF CHAR);
    VAR cwd: ARRAY 256 OF CHAR; i: INTEGER;
  BEGIN
    i := 0;
    IF Directories.DefaultDirectory(cwd) THEN
      WHILE (cwd[i] # 0X) & (cwd[i] = full[i]) DO INC(i) END;
      IF cwd[i] = 0X THEN Out.String("<cwd>") ELSE i := 0 END
    END;
    WHILE full[i] # 0X DO Out.Char(full[i]); INC(i) END
  END Shown;

  PROCEDURE Full(name: ARRAY OF CHAR);
  BEGIN
    ok := Directories.FullName(name, path);
    Out.String("full name of "); Out.String(name); Out.String(" ["); Shown(path); Out.String("]");
    IF ~ok THEN Out.String(" FALSE") END; Out.Ln
  END Full;

  PROCEDURE File(dir: ARRAY OF CHAR);
  BEGIN
    ok := Directories.DirectoryFile(dir, path);
    Out.String("directory file of "); Out.String(dir); Out.String(" ["); Shown(path); Out.String("]");
    IF ~ok THEN Out.String(" FALSE") END; Out.Ln
  END File;

  PROCEDURE Start(path: ARRAY OF CHAR);
  BEGIN
    Out.String("name of ["); Out.String(path); Out.String("] at "); Out.Int(Directories.NameStart(path), 0); Out.Ln
  END Start;

  PROCEDURE Find(pattern: ARRAY OF CHAR);
    VAR search: Directories.Search; count: INTEGER;
  BEGIN
    Directories.StartSearch(search); count := 0;
    WHILE Directories.NextFile(search, pattern, path) DO
      Out.String("found ["); Out.String(path); Out.String("]"); Out.Ln; INC(count)
    END;
    Out.String("files "); Out.String(pattern); Out.String(" "); Out.Int(count, 0); Out.Ln
  END Find;

  PROCEDURE Path(dir: ARRAY OF CHAR);
  BEGIN
    ok := Directories.MakePath(dir, "x.mod", path);
    Out.String("path ["); Out.String(path); Out.String("]"); IF ~ok THEN Out.String(" FALSE") END; Out.Ln
  END Path;

BEGIN
  Modules.GetArg(1, dir); Modules.GetArg(2, missing); Modules.GetArg(3, made); Modules.GetArg(4, name);
  Out.String("separator "); Out.Char(Directories.pathSeparator); Out.Ln;
  Path(dir); Path(""); Path("lib"); Path("lib/"); Path("DISK:"); Path("[LIB]");
  ok := Directories.MakePath("dir", "x.mod", s); Bool("cut short:", ok); Out.String("cut short ["); Out.String(s); Out.String("]"); Out.Ln;
  Sub(dir); Sub(""); Sub("lib"); Sub("[LIB]"); Sub("[]"); Sub("DISK:[A.]"); Sub("<A.B>"); Sub("DISK:"); Sub(name);
  ok := Directories.SubDirectory("[A]", "subdirectory", s); Bool("cut short:", ok); Out.String("cut short ["); Out.String(s); Out.String("]"); Out.Ln;
  ok := Directories.DefaultDirectory(path); Bool("default directory:", ok); Out.String("default ["); Shown(path); Out.String("]"); Out.Ln;
  Full(dir); Full(missing); Full("x.mod"); Full("x.mod;"); Full("x.mod;3"); Full("[-]"); Full("SYS$LOGIN:"); Full("[.NO-SUCH]x");
  Full("a/./b/../c/"); Full("/.."); Full(""); Full("x.mod.");
  ok := Directories.FullName("x.mod", s); Bool("cut short:", ok); Out.String("cut short ["); Out.String(s); Out.String("]"); Out.Ln;
  File(dir); File("[-]"); File("SYS$LOGIN:"); File("[]"); File("lib/");
  Start("dir/x.mod"); Start("DISK:[A]x.mod"); Start("<A>x.mod"); Start("x.mod");
  Bool("is a directory:", Directories.IsDirectory(dir));
  Bool("missing is a directory:", Directories.IsDirectory(missing));
  Bool("made is a directory:", Directories.IsDirectory(made));
  Bool("made:", Directories.MakeDirectory(made));
  Bool("made is a directory:", Directories.IsDirectory(made));
  Bool("made again:", Directories.MakeDirectory(made));
  Platform.GetEnv(name, value); Out.String("value ["); Out.String(value); Out.String("]"); Out.Ln;
  Platform.GetEnv("POC_NO_SUCH_NAME", value); Out.String("no value ["); Out.String(value); Out.String("]"); Out.Ln;
  Find("doomed.tmp"); Find("*.tmp"); Find("no-such-file*.xyz");
  value := "doomed.tmp";
  Bool("deleted:", Platform.Unlink(value) = 0);
  value := "no-such-file.tmp";
  Bool("deleted a missing file:", Platform.Unlink(value) = 0);
  Bool("PID positive:", Platform.PID > 0);
  Bool("CWD known:", Platform.CWD[0] # 0X);
  Out.String("System "); Out.Int(Platform.System("exit 1"), 0); Out.Ln;
  Platform.Exit(3)
END PlatformOut.
