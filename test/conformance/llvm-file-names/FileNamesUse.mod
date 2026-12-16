MODULE FileNamesUse;

  (* Runs a table of names through every procedure of FileNames in each
     syntax (doc/research/file-name-operations-survey.md, 5.5 step 1).
     The VMS Merge rows are 3.6.1's F$PARSE results. *)

  IMPORT FileNames, Out;

  CONST U = FileNames.unix; W = FileNames.windows; V = FileNames.vms;

  VAR result: ARRAY 300 OF CHAR;

  PROCEDURE Syntax(syntax: INTEGER);
  BEGIN
    IF syntax = U THEN Out.String("unix    ")
    ELSIF syntax = W THEN Out.String("windows ")
    ELSE Out.String("vms     ")
    END
  END Syntax;

  PROCEDURE Quoted(s: ARRAY OF CHAR);
  BEGIN
    Out.Char(22X); Out.String(s); Out.Char(22X)
  END Quoted;

  PROCEDURE ShowSpan(VAR text: ARRAY OF CHAR; span: FileNames.Span);
    VAR k: LONGINT;
  BEGIN
    Out.Char("|");
    FOR k := span.start TO span.end - 1 DO Out.Char(text[k]) END
  END ShowSpan;

  PROCEDURE Split(syntax: INTEGER; path: ARRAY OF CHAR);
    VAR parts: FileNames.Parts;
  BEGIN
    Syntax(syntax); Out.String("Split "); Quoted(path); Out.String(" ");
    IF FileNames.Split(syntax, path, parts) THEN
      ShowSpan(path, parts.node); ShowSpan(path, parts.device);
      ShowSpan(path, parts.directory); ShowSpan(path, parts.name);
      ShowSpan(path, parts.extension); ShowSpan(path, parts.version);
      Out.Char("|")
    ELSE
      Out.String("FALSE")
    END;
    Out.Ln
  END Split;

  PROCEDURE SplitFrom(syntax: INTEGER; text: ARRAY OF CHAR; start: LONGINT);
    VAR parts: FileNames.Parts; end: LONGINT;
  BEGIN
    Syntax(syntax); Out.String("SplitFrom "); Quoted(text); Out.Char(" "); Out.Int(start, 0);
    IF FileNames.SplitFrom(syntax, text, start, parts, end) THEN
      Out.String(" end "); Out.Int(end, 0); Out.Char(" ");
      ShowSpan(text, parts.node); ShowSpan(text, parts.device);
      ShowSpan(text, parts.directory); ShowSpan(text, parts.name);
      ShowSpan(text, parts.extension); ShowSpan(text, parts.version);
      Out.Char("|")
    ELSE
      Out.String(" FALSE")
    END;
    Out.Ln
  END SplitFrom;

  (* One line: the operation, its arguments, and its result. *)
  PROCEDURE Line(syntax: INTEGER; op, a, b, c: ARRAY OF CHAR; arguments: INTEGER; ok: BOOLEAN);
  BEGIN
    Syntax(syntax); Out.String(op); Out.Char(" "); Quoted(a);
    IF arguments > 1 THEN Out.Char(" "); Quoted(b) END;
    IF arguments > 2 THEN Out.Char(" "); Quoted(c) END;
    Out.String(" -> ");
    IF ok THEN Quoted(result) ELSE Out.String("FALSE "); Quoted(result) END;
    Out.Ln
  END Line;

  PROCEDURE Answer(syntax: INTEGER; op, a, b: ARRAY OF CHAR; arguments: INTEGER; answer: BOOLEAN);
  BEGIN
    Syntax(syntax); Out.String(op); Out.Char(" "); Quoted(a);
    IF arguments > 1 THEN Out.Char(" "); Quoted(b) END;
    IF answer THEN Out.String(" -> TRUE") ELSE Out.String(" -> FALSE") END;
    Out.Ln
  END Answer;

  PROCEDURE Parts(syntax: INTEGER; path: ARRAY OF CHAR);
  BEGIN
    Line(syntax, "NodePart", path, "", "", 1, FileNames.NodePart(syntax, path, result));
    Line(syntax, "DevicePart", path, "", "", 1, FileNames.DevicePart(syntax, path, result));
    Line(syntax, "DirectoryPart", path, "", "", 1, FileNames.DirectoryPart(syntax, path, result));
    Line(syntax, "NamePart", path, "", "", 1, FileNames.NamePart(syntax, path, result));
    Line(syntax, "BaseName", path, "", "", 1, FileNames.BaseName(syntax, path, result));
    Line(syntax, "Extension", path, "", "", 1, FileNames.Extension(syntax, path, result));
    Line(syntax, "Version", path, "", "", 1, FileNames.Version(syntax, path, result));
    Line(syntax, "WithoutVersion", path, "", "", 1, FileNames.WithoutVersion(syntax, path, result))
  END Parts;

  PROCEDURE Questions(syntax: INTEGER; path: ARRAY OF CHAR);
  BEGIN
    Answer(syntax, "HasDevice", path, "", 1, FileNames.HasDevice(syntax, path));
    Answer(syntax, "IsRooted", path, "", 1, FileNames.IsRooted(syntax, path));
    Answer(syntax, "IsComplete", path, "", 1, FileNames.IsComplete(syntax, path));
    Answer(syntax, "IsRoot", path, "", 1, FileNames.IsRoot(syntax, path))
  END Questions;

  PROCEDURE Directories(syntax: INTEGER; dir: ARRAY OF CHAR);
  BEGIN
    Line(syntax, "DirectoryFile", dir, "", "", 1, FileNames.DirectoryFile(syntax, dir, result));
    Line(syntax, "AsDirectory", dir, "", "", 1, FileNames.AsDirectory(syntax, dir, result));
    Line(syntax, "ParentDirectory", dir, "", "", 1, FileNames.ParentDirectory(syntax, dir, result))
  END Directories;

  PROCEDURE Merge(syntax: INTEGER; name, defaults: ARRAY OF CHAR);
  BEGIN
    Line(syntax, "Merge", name, defaults, "", 2, FileNames.Merge(syntax, name, defaults, result))
  END Merge;

  PROCEDURE MakePath(syntax: INTEGER; dir, name: ARRAY OF CHAR);
  BEGIN
    Line(syntax, "MakePath", dir, name, "", 2, FileNames.MakePath(syntax, dir, name, result))
  END MakePath;

  PROCEDURE RelativeName(syntax: INTEGER; path, dir: ARRAY OF CHAR);
  BEGIN
    Line(syntax, "RelativeName", path, dir, "", 2, FileNames.RelativeName(syntax, path, dir, result))
  END RelativeName;

  PROCEDURE Compose(syntax: INTEGER; dir, base, ext: ARRAY OF CHAR);
  BEGIN
    Line(syntax, "Compose", dir, base, ext, 3, FileNames.Compose(syntax, dir, base, ext, result))
  END Compose;

  PROCEDURE ReplaceExtension(syntax: INTEGER; path, ext: ARRAY OF CHAR);
  BEGIN
    Line(syntax, "ReplaceExtension", path, ext, "", 2,
         FileNames.ReplaceExtension(syntax, path, ext, result))
  END ReplaceExtension;

  PROCEDURE SubDirectory(syntax: INTEGER; dir, name: ARRAY OF CHAR);
  BEGIN
    Line(syntax, "SubDirectory", dir, name, "", 2, FileNames.SubDirectory(syntax, dir, name, result))
  END SubDirectory;

  PROCEDURE HasExtension(syntax: INTEGER; path, ext: ARRAY OF CHAR);
  BEGIN
    Answer(syntax, "HasExtension", path, ext, 2, FileNames.HasExtension(syntax, path, ext))
  END HasExtension;

  PROCEDURE IsInDirectory(syntax: INTEGER; dir, path: ARRAY OF CHAR);
  BEGIN
    Answer(syntax, "IsInDirectory", dir, path, 2, FileNames.IsInDirectory(syntax, dir, path))
  END IsInDirectory;

  PROCEDURE SameName(syntax: INTEGER; a, b: ARRAY OF CHAR);
  BEGIN
    Answer(syntax, "SameName", a, b, 2, FileNames.SameName(syntax, a, b))
  END SameName;

  PROCEDURE IsValidName(syntax: INTEGER; name: ARRAY OF CHAR);
  BEGIN
    Answer(syntax, "IsValidName", name, "", 1, FileNames.IsValidName(syntax, name))
  END IsValidName;

  PROCEDURE IsValidDevice(syntax: INTEGER; device: ARRAY OF CHAR);
  BEGIN
    Answer(syntax, "IsValidDevice", device, "", 1, FileNames.IsValidDevice(syntax, device))
  END IsValidDevice;

  PROCEDURE System(syntax: INTEGER);
  BEGIN
    Syntax(syntax); Out.String("ListSeparator "); Out.Char(FileNames.ListSeparator(syntax)); Out.Ln;
    Line(syntax, "NullDevice", "", "", "", 0, FileNames.NullDevice(syntax, result))
  END System;

  PROCEDURE Unix;
  BEGIN
    Split(U, ""); Split(U, "a/b/"); Split(U, "/"); Split(U, "//x"); Split(U, ".bashrc");
    Split(U, "foo."); Split(U, "x.tar.gz"); Split(U, "/a/b/c.d"); Split(U, ".."); Split(U, "...a");
    Split(U, "a/.x.y"); Split(U, "C:x");
    SplitFrom(U, "a/b c,d", 2);
    Parts(U, "/a/b/x.tar.gz"); Parts(U, "a/.bashrc");
    Questions(U, "/a/b"); Questions(U, "a/b"); Questions(U, "/"); Questions(U, "//");
    Questions(U, "");
    HasExtension(U, "x.Mod", ".Mod"); HasExtension(U, "x.Mod", ".mod");
    HasExtension(U, "x.", "."); HasExtension(U, "x", ""); HasExtension(U, "x.c", "c");
    IsInDirectory(U, "/a/b/", "/a/b/c"); IsInDirectory(U, "/a/b", "/a/b/c/d");
    IsInDirectory(U, "/a/b", "/a/bc"); IsInDirectory(U, "/a/b/", "/a/b/");
    IsInDirectory(U, "a/", "/a/x"); IsInDirectory(U, "", "x"); IsInDirectory(U, "/", "/x/y");
    SameName(U, "a/B", "a/b"); SameName(U, "a/b", "a/b");
    IsValidName(U, "x.c"); IsValidName(U, "."); IsValidName(U, ".."); IsValidName(U, "a/b");
    IsValidName(U, "...");
    IsValidDevice(U, "C:");
    System(U);
    Merge(U, "foo", "/a/x.c"); Merge(U, "/b/f", "/a/x.c"); Merge(U, "b/f", "/a/"); Merge(U, "", "/a/x.c");
    Merge(U, "f.", "/a/x.c");
    MakePath(U, "a/b", "c.d"); MakePath(U, "a/b/", "c"); MakePath(U, "", "c"); MakePath(U, "a", "/x");
    MakePath(U, "/", "x");
    RelativeName(U, "/a/b/c/f.c", "/a/b"); RelativeName(U, "/a/b/c/f.c", "/a/b/");
    RelativeName(U, "/a/b", "/a/b"); RelativeName(U, "/a/bc/f", "/a/b"); RelativeName(U, "/x/f", "/a");
    RelativeName(U, "/x", "/"); RelativeName(U, "a/b", ""); RelativeName(U, "a/b", "a");
    RelativeName(U, "a/b", "/a");
    Compose(U, "a", "x", ".c"); Compose(U, "a", "x", ""); Compose(U, "a", "x", ".");
    Compose(U, "a", "", ".c"); Compose(U, "a", "x.y", ".c"); Compose(U, "a", "x", "c");
    Compose(U, "a", "x", ".c/d"); Compose(U, "a", "b/x", ".c");
    ReplaceExtension(U, "a/x.c", ".o"); ReplaceExtension(U, "a/x.c", ""); ReplaceExtension(U, "a/x", ".o");
    ReplaceExtension(U, "a/", ".o"); ReplaceExtension(U, ".bashrc", ".o"); ReplaceExtension(U, "x.c", ".");
    SubDirectory(U, "a/b", "c"); SubDirectory(U, "", "c"); SubDirectory(U, "/", "c");
    SubDirectory(U, "a", "b/c"); SubDirectory(U, "a", ".."); SubDirectory(U, "a", "");
    Directories(U, "a/b/"); Directories(U, "a/b"); Directories(U, "/"); Directories(U, "a/");
    Directories(U, "/a/"); Directories(U, ""); Directories(U, "a/.."); Directories(U, "a//")
  END Unix;

  PROCEDURE Windows;
  BEGIN
    Split(W, "C:x"); Split(W, "C:"); Split(W, "\x"); Split(W, "C:\a\b.c"); Split(W, "a/b\c.d");
    Split(W, "\\server\share\d\f"); Split(W, "//server/share/d/f");
    Split(W, "\\?\UNC\server\share\f"); Split(W, "\\?\C:\f"); Split(W, "\\.\COM1");
    Split(W, "\\server"); Split(W, "\\"); Split(W, "a|b"); Split(W, "f:x");
    SplitFrom(W, "C:\a\b.c|more", 0);
    Parts(W, "C:\a\b.tar.gz"); Parts(W, "\\server\share\d\f.txt");
    Questions(W, "C:x"); Questions(W, "C:"); Questions(W, "\x"); Questions(W, "C:\x");
    Questions(W, "C:\"); Questions(W, "\"); Questions(W, "\\server\share"); Questions(W, "\\server\share\");
    Questions(W, "\\server"); Questions(W, "\\?\C:\");
    HasExtension(W, "X.MOD", ".mod");
    IsInDirectory(W, "C:\a\", "c:/A/b"); IsInDirectory(W, "C:\a\", "D:\a\b");
    IsInDirectory(W, "C:\a", "C:\ab");
    SameName(W, "C:\A\b", "c:/a/B");
    IsValidName(W, "CON"); IsValidName(W, "nul.txt"); IsValidName(W, "COM1"); IsValidName(W, "com0");
    IsValidName(W, "x."); IsValidName(W, "x "); IsValidName(W, "a:b"); IsValidName(W, "x.txt");
    IsValidName(W, "CON .txt"); IsValidName(W, "conin$"); IsValidName(W, "CONSOLE");
    IsValidDevice(W, "C:"); IsValidDevice(W, "1:"); IsValidDevice(W, "CC:");
    System(W);
    Merge(W, "C:b", "C:\a\"); Merge(W, "C:b", "D:\x\"); Merge(W, "\a\f", "D:\x\");
    Merge(W, "C:a\f", "D:\x\"); Merge(W, "f", "c:\x\y.c"); Merge(W, "\\s\sh\f", "C:\x\");
    MakePath(W, "C:", "x"); MakePath(W, "C:\a", "x"); MakePath(W, "C:\a/", "x"); MakePath(W, "C:\a", "\x");
    MakePath(W, "C:\a", "D:x"); MakePath(W, "C:\a", "c:x");
    RelativeName(W, "C:\a\b\f.c", "C:\a"); RelativeName(W, "c:\A\b", "C:\a\");
    RelativeName(W, "C:\x\f", "C:\a"); RelativeName(W, "D:\x\f", "C:\a");
    RelativeName(W, "\\srv\sh\a\f", "\\srv\sh\a"); RelativeName(W, "C:x", "C:\a");
    Compose(W, "C:\a", "x", ".c"); Compose(W, "C:\a", "x", ".c\d");
    ReplaceExtension(W, "C:\a\x.c", ".obj");
    SubDirectory(W, "C:", "c"); SubDirectory(W, "C:\a", "c"); SubDirectory(W, "C:\a", "CON");
    SubDirectory(W, "C:\a", "a:b");
    Directories(W, "C:\a\b\"); Directories(W, "C:\"); Directories(W, "C:a\"); Directories(W, "C:");
    Directories(W, "\\server\share\"); Directories(W, "\\server\share\d\"); Directories(W, "a/b")
  END Windows;

  PROCEDURE Vms;
  BEGIN
    Split(V, "DEV:[A.B]F.C;3"); Split(V, "FOO.BAR.3"); Split(V, "FOO.;"); Split(V, "[.X]");
    Split(V, "[-]"); Split(V, "[]"); Split(V, "<A.B>"); Split(V, "NODE::DEV:F");
    Split(V, 'NODE"u p"::DEV:F'); Split(V, "_DUA1:[000000]"); Split(V, "SYS$LOGIN:F");
    Split(V, "DEV:F"); Split(V, "[A]F"); Split(V, "[A.]"); Split(V, "X.DIR;1");
    Split(V, "A::B::DEV:[X]Y.Z;-1"); Split(V, "F.C.*"); Split(V, "F.C;*"); Split(V, "*.*;*");
    Split(V, "[A"); Split(V, "[A B]F"); Split(V, "A.B.C"); Split(V, "A,B.C"); Split(V, "F.C;"); Split(V, "F.");
    Split(V, ".C"); Split(V, ";7"); Split(V, "DUA1:[X]DUA0:F.C"); Split(V, "DUA1:[X][Y]F.C");
    SplitFrom(V, "A.B,C.D", 0); SplitFrom(V, "A.B,C.D", 4); SplitFrom(V, "X.Y Z", 0);
    SplitFrom(V, "[A", 0); SplitFrom(V, "A.B", 9);
    Parts(V, "NODE::DUA1:[A.B]F.C;3"); Parts(V, "FOO.BAR.3"); Parts(V, "[A]"); Parts(V, "F.C;");
    Questions(V, "DEV:[A]F"); Questions(V, "[A]F"); Questions(V, "DEV:[.A]F"); Questions(V, "DEV:[-]");
    Questions(V, "DEV:[]"); Questions(V, "DEV:[000000]"); Questions(V, "[000000]"); Questions(V, "<000000>");
    Questions(V, "SYS$LOGIN:F"); Questions(V, "DEV:[000000.A]");
    HasExtension(V, "F.c;3", ".C"); HasExtension(V, "F.;", "."); HasExtension(V, "F", "");
    HasExtension(V, "F.C", ".C;1");
    IsInDirectory(V, "DEV:[A]", "dev:[a.b]F.C"); IsInDirectory(V, "DEV:[A]", "DEV:[AB]F.C");
    IsInDirectory(V, "DEV:[A]", "DEV:[A]F.C"); IsInDirectory(V, "DEV:[A]", "OTHER:[A.B]F");
    IsInDirectory(V, "DEV:[000000]", "DEV:[A.B]F"); IsInDirectory(V, "DEV:[A]", "DEV:<A.B>F");
    IsInDirectory(V, "[]", "[.A]F"); IsInDirectory(V, "[]", "[A]F"); IsInDirectory(V, "[-]", "[-.A]F");
    IsInDirectory(V, "[-]", "[--]F"); IsInDirectory(V, "DEV:[A]F.C", "DEV:[A]F.C");
    IsInDirectory(V, "DEV:[000000.A]", "DEV:[A.B]");
    SameName(V, "dev:<a>f.c", "DEV:[A]F.C"); SameName(V, "DEV:[A]F.C", "DEV:[A]F.C;1");
    IsValidName(V, "F.C"); IsValidName(V, "A-B_C$D.E"); IsValidName(V, "A.B.C"); IsValidName(V, "A,B");
    IsValidName(V, "123456789012345678901234567890123456789.C");
    IsValidName(V, "1234567890123456789012345678901234567890.C");
    IsValidName(V, "F.1234567890123456789012345678901234567890");
    IsValidName(V, ".C"); IsValidName(V, "F."); IsValidName(V, ".");
    IsValidDevice(V, "DUA1:"); IsValidDevice(V, "_DUA1:"); IsValidDevice(V, "SYS$LOGIN:");
    IsValidDevice(V, "_:"); IsValidDevice(V, "DUA1"); IsValidDevice(V, "A-B:");
    System(V);
    (* 3.6.1's F$PARSE results *)
    Merge(V, "DUA0:F.C", "DUA1:[X]"); Merge(V, "[A]F", "DUA0:"); Merge(V, "FOO.", ".OBJ");
    Merge(V, "FOO", ".OBJ"); Merge(V, "FOO.;", ".OBJ;5"); Merge(V, "FOO", ".OBJ;5");
    Merge(V, ";7", "X.Y;5"); Merge(V, "NODE::F.C", "DUA1:[X]Y.Z"); Merge(V, ".C", "Z.Q");
    Merge(V, "FOO;", ".OBJ;5"); Merge(V, "F.C;", "X.Y;5"); Merge(V, "F", "X.Y;");
    Merge(V, "F", "[.B]"); Merge(V, "F", "[-]"); Merge(V, "[.A]F", "DUA1:[X]");
    Merge(V, "DUA1:[X]DUA0:F.C", "Z.Q");
    MakePath(V, "DUA1:[A]", "X.COM"); MakePath(V, "DUA1:[A]", "SYS$LOGIN:X.COM");
    MakePath(V, "SYS$LOGIN", "X.COM"); MakePath(V, "DUA1:[A]", "[.B]X.COM");
    MakePath(V, "DUA1:[A]", "[-]X.COM"); MakePath(V, "DUA1:[A.B]", "[-]X.COM");
    MakePath(V, "DUA1:[A]", "[--]X.COM"); MakePath(V, "DUA1:[A]", "[]X.COM");
    MakePath(V, "[.A]", "[-.B]X"); MakePath(V, "[-]", "[-]X"); MakePath(V, "DUA1:", "[.B]X");
    MakePath(V, "", "X.C"); MakePath(V, "DUA1:[A]F.C", "X"); MakePath(V, "ROOT:[A.]", "[.B]X");
    MakePath(V, "ROOT:[A.]", "[-]X"); MakePath(V, "DUA1:[A]", "[B]X");
    MakePath(V, "DUA1:[A]", "DUA0:F.C"); MakePath(V, "DUA1:[A]", "NODE::F");
    RelativeName(V, "DUA1:[A.B.C]F.C;3", "DUA1:[A]"); RelativeName(V, "DUA1:[A]F.C", "DUA1:[A]");
    RelativeName(V, "dua1:[a.b]F.C", "DUA1:[A]"); RelativeName(V, "DUA1:[X]F", "DUA1:[A]");
    RelativeName(V, "DUA0:[X]F", "DUA1:[A]"); RelativeName(V, "DUA1:[AB]F", "DUA1:[A]");
    RelativeName(V, "DUA1:[A.B]F", "DUA1:[000000]"); RelativeName(V, "DUA1:[000000.A]F", "DUA1:[A]");
    RelativeName(V, "[.A.B]F", "[.A]"); RelativeName(V, "DUA1:[A.B]F", "DUA1:[A]X.Y");
    RelativeName(V, "NODE::DUA1:[A]F", "NODE::DUA1:[A]");
    Compose(V, "DUA1:[A]", "F", ".C"); Compose(V, "DUA1:[A]", "F", ""); Compose(V, "DUA1:[A]", "F", ".");
    Compose(V, "DUA1:[A]", "F.D", ".C"); Compose(V, "DUA1:[A]", "", ".C"); Compose(V, "DUA1:[A]", "F", ".C;3");
    ReplaceExtension(V, "DUA1:[A]F.C;3", ".OBJ"); ReplaceExtension(V, "FOO.BAR.3", ".OBJ");
    ReplaceExtension(V, "F.C", ""); ReplaceExtension(V, "F;3", ".C"); ReplaceExtension(V, "[A]", ".C");
    ReplaceExtension(V, "F.C;", ".OBJ");
    SubDirectory(V, "DEV:[A.B]", "C"); SubDirectory(V, "ROOT:[POC]", "C"); SubDirectory(V, "", "C");
    SubDirectory(V, "[]", "C"); SubDirectory(V, "DEV:[000000]", "C"); SubDirectory(V, "DEV:", "C");
    SubDirectory(V, "[A.]", "C"); SubDirectory(V, "[-]", "C"); SubDirectory(V, "<A>", "C");
    SubDirectory(V, "[A]F.C", "C"); SubDirectory(V, "[A]", "C.D"); SubDirectory(V, "[A]", "-");
    SubDirectory(V, "[A.B.C.D.E.F.G]", "H"); SubDirectory(V, "[A.B.C.D.E.F.G.H]", "I");
    SubDirectory(V, "[000000.A.B.C.D.E.F.G]", "H");
    SubDirectory(V, "[A]", "1234567890123456789012345678901234567890");
    Directories(V, "DEV:[DIR.SUB.SUBSUB]"); Directories(V, "DEV:[DIR]"); Directories(V, "DEV:[000000]");
    Directories(V, "DEV:[000000.DIR.SUB]"); Directories(V, "<DIR.SUB>"); Directories(V, "[.A.B]");
    Directories(V, "[.A]"); Directories(V, "[-.A]"); Directories(V, "[-]"); Directories(V, "[]");
    Directories(V, "DEV:"); Directories(V, "[A.]"); Directories(V, "");
    Directories(V, "DEV:[DIR]SUB.DIR;1"); Directories(V, "DEV:[000000]DIR.DIR");
    Directories(V, "DEV:[000000]000000.DIR;1"); Directories(V, "SUB.DIR"); Directories(V, "SUB.dir.1");
    Directories(V, "SUB.DIR;2"); Directories(V, "DEV:SUB.DIR"); Directories(V, ".DIR");
    Directories(V, "[--]")
  END Vms;

BEGIN
  Unix; Windows; Vms
END FileNamesUse.
