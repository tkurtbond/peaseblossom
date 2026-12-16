MODULE FileNames;

  (* File names taken apart and put together in the syntax of Unix,
     Windows or VMS, whatever the host. Every procedure takes the syntax
     as its first parameter, works for each syntax on every host, and
     only reads and writes text: nothing here asks the system about a
     file, so a device that is a logical name, a symbolic link or a
     drive's current directory is never looked up. That is Directories'
     business.

     A name is split into six parts that lie end to end and add back up
     to it (Parts): node, device, directory, name, extension and version.
     Each part keeps its own punctuation, so an empty part was not given,
     and a part that is only its punctuation, an extension "." or a
     version ";", was given empty.

     Every procedure that produces a name returns whether it did: FALSE
     when its input does not parse in the syntax, when the operation does
     not apply to it, or when the result does not fit in the array given
     for it, which is then "". An extension given as an argument is ""
     (none), "." (empty) or "." followed by characters that are neither a
     "." nor a separator of the syntax; any other makes the procedure
     return FALSE.

     Pure Oberon-2, with no SYSTEM, no NEW and no system calls, so the
     same source (rtl/common) serves every target. The design is in
     doc/research/file-name-operations-survey.md, section 5. *)

  CONST
    (* syntaxes *)
    unix* = 0; windows* = 1; vms* = 2;

    vmsLevels = 8;  (* ODS-2's deepest directory *)
    vmsComponentLength = 39;  (* ODS-2's longest name, type or directory *)
    vmsDirectoryLength = 255;  (* the longest VMS directory taken apart *)
    workLength = 1024;  (* the longest dir MakePath merges a name with *)

  TYPE
    (* characters start..end-1 of a name; empty if start = end *)
    Span* = RECORD
      start*, end*: LONGINT
    END;

    (* A name's parts, as spans of the text it was split from:
         node       VMS "NODE::", "NODE"user pass"::"; Windows "\\server",
                    "\\?\UNC\server", "\\?", "\\."
         device     VMS "DUA1:", "SYS$LOGIN:", "_DUA1:"; Windows "C:",
                    "\share", "\C:", "\COM1"
         directory  "/a/b/", "a/b/", "\a\b\", "[A.B]", "[.A]", "[-]", "<A>",
                    with its terminator
         name       "x.tar", "X", ".bashrc"
         extension  ".gz", ".COM", "." for an empty one
         version    VMS ";3", ";", ".3"
       Unix has no node or device, and only VMS has versions. *)
    Parts* = RECORD
      node*, device*, directory*, name*, extension*, version*: Span
    END;

    (* A VMS directory taken apart: [A.B] is rooted with components "A.B",
       [-.A] has one up and components "A", [] neither. *)
    VmsDirectory = RECORD
      rooted: BOOLEAN;  (* starts at the device's root *)
      masterPrefix: BOOLEAN;  (* written [000000.A] *)
      rootedLogical: BOOLEAN;  (* written [A.], as a concealed device's root *)
      ups: LONGINT;  (* the leading "-"s of a relative one *)
      components: ARRAY vmsDirectoryLength + 1 OF CHAR;  (* joined by "." *)
      length: LONGINT;  (* of components *)
      open, close: CHAR  (* "[" and "]", or "<" and ">" *)
    END;

  (* Characters *)

  PROCEDURE IsLetter(c: CHAR): BOOLEAN;
  BEGIN
    IF (c >= "A") & (c <= "Z") THEN RETURN TRUE END;
    RETURN (c >= "a") & (c <= "z")
  END IsLetter;

  PROCEDURE IsDigit(c: CHAR): BOOLEAN;
  BEGIN
    RETURN (c >= "0") & (c <= "9")
  END IsDigit;

  PROCEDURE UpperCase(c: CHAR): CHAR;
  BEGIN
    IF (c >= "a") & (c <= "z") THEN c := CHR(ORD(c) - ORD("a") + ORD("A")) END;
    RETURN c
  END UpperCase;

  (* Whether c separates directories in syntax's names: "/" on Unix, "\"
     and "/" on Windows; VMS has none. *)
  PROCEDURE IsSeparator(syntax: INTEGER; c: CHAR): BOOLEAN;
  BEGIN
    IF c = "/" THEN RETURN syntax # vms END;
    IF c = "\" THEN RETURN syntax = windows END;
    RETURN FALSE
  END IsSeparator;

  (* c as syntax compares names: Windows and VMS ignore case, Windows takes
     "/" for "\", and VMS "<" and ">" for "[" and "]". *)
  PROCEDURE Folded(syntax: INTEGER; c: CHAR): CHAR;
  BEGIN
    IF syntax = windows THEN
      c := UpperCase(c);
      IF c = "/" THEN c := "\" END
    ELSIF syntax = vms THEN
      c := UpperCase(c);
      IF c = "<" THEN c := "[" ELSIF c = ">" THEN c := "]" END
    END;
    RETURN c
  END Folded;

  (* Whether c can be in a VMS node, device, logical name or directory
     component. *)
  PROCEDURE IsVmsWordChar(c: CHAR): BOOLEAN;
    VAR result: BOOLEAN;
  BEGIN
    CASE c OF
      "A".."Z", "a".."z", "0".."9", "$", "_", "-": result := TRUE
    ELSE result := FALSE
    END;
    RETURN result
  END IsVmsWordChar;

  (* Whether c can be in a VMS name, type or version: a word's characters
     and the wildcards "*" and "%". *)
  PROCEDURE IsVmsNameChar(c: CHAR): BOOLEAN;
  BEGIN
    IF (c = "*") OR (c = "%") THEN RETURN TRUE END;
    RETURN IsVmsWordChar(c)
  END IsVmsNameChar;

  (* Whether c can be inside a VMS directory's brackets. *)
  PROCEDURE IsVmsDirectoryChar(c: CHAR): BOOLEAN;
  BEGIN
    IF c = "." THEN RETURN TRUE END;
    RETURN IsVmsNameChar(c)
  END IsVmsDirectoryChar;

  (* Whether c can be in a Windows name, separators included: not a
     control character or one of < > " | ? *. *)
  PROCEDURE IsWindowsNameChar(c: CHAR): BOOLEAN;
    VAR result: BOOLEAN;
  BEGIN
    CASE c OF
      0X..1FX, "<", ">", 22X, "|", "?", "*": result := FALSE
    ELSE result := TRUE
    END;
    RETURN result
  END IsWindowsNameChar;

  (* Whether c can continue a Unix or Windows name. *)
  PROCEDURE ContinuesName(syntax: INTEGER; c: CHAR): BOOLEAN;
  BEGIN
    IF syntax = windows THEN RETURN IsWindowsNameChar(c) END;
    RETURN c # 0X
  END ContinuesName;

  (* Strings *)

  PROCEDURE Length(VAR s: ARRAY OF CHAR): LONGINT;
    VAR k: LONGINT;
  BEGIN
    k := 0;
    WHILE (k < LEN(s)) & (s[k] # 0X) DO INC(k) END;
    RETURN k
  END Length;

  (* Appends text[from..to-1] to result, whose first length characters are
     in use, or sets length to -1 if it would leave no room for a 0X after
     it. A length of -1 stays -1. *)
  PROCEDURE AppendRange(VAR result: ARRAY OF CHAR; VAR length: LONGINT;
                        VAR text: ARRAY OF CHAR; from, to: LONGINT);
    VAR k: LONGINT;
  BEGIN
    IF length >= 0 THEN
      IF length + (to - from) < LEN(result) THEN
        k := from;
        WHILE k < to DO result[length] := text[k]; INC(length); INC(k) END
      ELSE
        length := -1
      END
    END
  END AppendRange;

  PROCEDURE AppendSpan(VAR result: ARRAY OF CHAR; VAR length: LONGINT;
                       VAR text: ARRAY OF CHAR; span: Span);
  BEGIN
    AppendRange(result, length, text, span.start, span.end)
  END AppendSpan;

  PROCEDURE AppendString(VAR result: ARRAY OF CHAR; VAR length: LONGINT; text: ARRAY OF CHAR);
  BEGIN
    AppendRange(result, length, text, 0, Length(text))
  END AppendString;

  PROCEDURE AppendChar(VAR result: ARRAY OF CHAR; VAR length: LONGINT; c: CHAR);
  BEGIN
    IF length >= 0 THEN
      IF length + 1 < LEN(result) THEN
        result[length] := c; INC(length)
      ELSE
        length := -1
      END
    END
  END AppendChar;

  (* Ends result after its first length characters and returns TRUE, or,
     for a length of -1, makes it "" and returns FALSE. *)
  PROCEDURE Finish(VAR result: ARRAY OF CHAR; length: LONGINT): BOOLEAN;
  BEGIN
    IF length < 0 THEN
      result[0] := 0X;
      RETURN FALSE
    END;
    result[length] := 0X;
    RETURN TRUE
  END Finish;

  (* Whether text[from..to-1] and other[otherFrom..otherFrom+to-from-1] are
     the same, as syntax compares names. *)
  PROCEDURE SameRange(syntax: INTEGER; VAR text: ARRAY OF CHAR; from, to: LONGINT;
                      VAR other: ARRAY OF CHAR; otherFrom: LONGINT): BOOLEAN;
  BEGIN
    WHILE from < to DO
      IF Folded(syntax, text[from]) # Folded(syntax, other[otherFrom]) THEN RETURN FALSE END;
      INC(from); INC(otherFrom)
    END;
    RETURN TRUE
  END SameRange;

  (* Whether text[span] and other are the same, ignoring case. *)
  PROCEDURE SpanIs(VAR text: ARRAY OF CHAR; span: Span; other: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    IF span.end - span.start # Length(other) THEN RETURN FALSE END;
    RETURN SameRange(vms, text, span.start, span.end, other, 0)
  END SpanIs;

  (* Whether text[k..] starts with prefix. *)
  PROCEDURE SpanIsPrefix(VAR text: ARRAY OF CHAR; k: LONGINT; prefix: ARRAY OF CHAR): BOOLEAN;
    VAR j: LONGINT;
  BEGIN
    j := 0;
    WHILE (j < LEN(prefix)) & (prefix[j] # 0X) DO
      IF k + j >= LEN(text) THEN RETURN FALSE END;
      IF text[k + j] # prefix[j] THEN RETURN FALSE END;
      INC(j)
    END;
    RETURN TRUE
  END SpanIsPrefix;

  PROCEDURE IsEmpty(span: Span): BOOLEAN;
  BEGIN
    RETURN span.end = span.start
  END IsEmpty;

  (* Splitting *)

  PROCEDURE SetAll(VAR parts: Parts; position: LONGINT);
  BEGIN
    parts.node.start := position; parts.node.end := position;
    parts.device := parts.node; parts.directory := parts.node;
    parts.name := parts.node; parts.extension := parts.node; parts.version := parts.node
  END SetAll;

  (* The name and extension of text[start..end-1], a file's own name on
     Unix or Windows: the extension starts at its last ".", unless that is
     one of the dots it starts with. *)
  PROCEDURE SplitLeaf(VAR text: ARRAY OF CHAR; start, end: LONGINT; VAR parts: Parts);
    VAR k, dot: LONGINT;
  BEGIN
    k := start;
    WHILE (k < end) & (text[k] = ".") DO INC(k) END;
    dot := end;
    WHILE k < end DO
      IF text[k] = "." THEN dot := k END;
      INC(k)
    END;
    parts.name.start := start; parts.name.end := dot;
    parts.extension.start := dot; parts.extension.end := end;
    parts.version.start := end; parts.version.end := end
  END SplitLeaf;

  (* The directory, name and extension of a Unix or Windows name from
     text[start], up to the first character that cannot continue it. *)
  PROCEDURE SplitPath(syntax: INTEGER; VAR text: ARRAY OF CHAR; start, length: LONGINT;
                      VAR parts: Parts; VAR end: LONGINT);
    VAR k, leaf: LONGINT;
  BEGIN
    k := start; leaf := start;
    WHILE (k < length) & ContinuesName(syntax, text[k]) DO
      IF IsSeparator(syntax, text[k]) THEN leaf := k + 1 END;
      INC(k)
    END;
    parts.directory.start := start; parts.directory.end := leaf;
    SplitLeaf(text, leaf, k, parts);
    end := k
  END SplitPath;

  (* Where the Windows name component starting at text[k] ends: at a
     separator or a character no name can have. *)
  PROCEDURE ComponentEnd(VAR text: ARRAY OF CHAR; k, length: LONGINT): LONGINT;
  BEGIN
    WHILE (k < length) & IsWindowsNameChar(text[k]) & ~IsSeparator(windows, text[k]) DO INC(k) END;
    RETURN k
  END ComponentEnd;

  (* Whether text[k..] is "\UNC\", in either case and with either
     separator. *)
  PROCEDURE IsUncPrefix(VAR text: ARRAY OF CHAR; k, length: LONGINT): BOOLEAN;
  BEGIN
    IF k + 4 >= length THEN RETURN FALSE END;
    IF ~IsSeparator(windows, text[k]) THEN RETURN FALSE END;
    IF ~IsSeparator(windows, text[k + 4]) THEN RETURN FALSE END;
    IF UpperCase(text[k + 1]) # "U" THEN RETURN FALSE END;
    IF UpperCase(text[k + 2]) # "N" THEN RETURN FALSE END;
    RETURN UpperCase(text[k + 3]) = "C"
  END IsUncPrefix;

  (* The node and device of a Windows name from text[start], returning
     where they end: a share's server and share, a device namespace's
     \\? or \\. and what follows it, or a drive. *)
  PROCEDURE SplitWindowsDrive(VAR text: ARRAY OF CHAR; start, length: LONGINT;
                              VAR parts: Parts): LONGINT;
    VAR p, q: LONGINT; namespace: BOOLEAN;
  BEGIN
    p := start;
    SetAll(parts, start);
    IF (p + 1 < length) & IsSeparator(windows, text[p]) & IsSeparator(windows, text[p + 1]) THEN
      namespace := FALSE;
      IF (p + 2 < length) & ((text[p + 2] = "?") OR (text[p + 2] = ".")) THEN
        IF p + 3 = length THEN
          namespace := TRUE
        ELSIF IsSeparator(windows, text[p + 3]) THEN
          namespace := TRUE
        END
      END;
      IF namespace THEN
        q := p + 3;
        IF (text[p + 2] = "?") & IsUncPrefix(text, q, length) THEN
          q := ComponentEnd(text, q + 5, length)  (* the server *)
        END
      ELSE
        q := ComponentEnd(text, p + 2, length);  (* the server *)
        IF q = p + 2 THEN q := p END  (* no server: not a share *)
      END;
      p := q;
      parts.node.end := p;
      parts.device.start := p; parts.device.end := p;
      IF (p > start) & (p < length) & IsSeparator(windows, text[p]) THEN
        q := ComponentEnd(text, p + 1, length);
        IF q > p + 1 THEN p := q; parts.device.end := p END
      END
    ELSIF (p + 1 < length) & IsLetter(text[p]) & (text[p + 1] = ":") THEN
      p := p + 2;
      parts.device.end := p
    END;
    RETURN p
  END SplitWindowsDrive;

  (* Where the characters of a VMS word starting at text[k] end. *)
  PROCEDURE WordEnd(VAR text: ARRAY OF CHAR; k, length: LONGINT): LONGINT;
  BEGIN
    WHILE (k < length) & IsVmsWordChar(text[k]) DO INC(k) END;
    RETURN k
  END WordEnd;

  (* Whether a "." at text[k-1], after an extension, starts a version: it
     is followed by a digit, "-", "*" or what cannot be in a name. *)
  PROCEDURE StartsVersion(VAR text: ARRAY OF CHAR; k, length: LONGINT): BOOLEAN;
    VAR c: CHAR;
  BEGIN
    IF k >= length THEN RETURN TRUE END;
    c := text[k];
    IF IsDigit(c) THEN RETURN TRUE END;
    IF (c = "-") OR (c = "*") THEN RETURN TRUE END;
    RETURN ~IsVmsNameChar(c)
  END StartsVersion;

  (* Where the version number starting at text[k] ends. *)
  PROCEDURE VersionEnd(VAR text: ARRAY OF CHAR; k, length: LONGINT): LONGINT;
  BEGIN
    IF (k < length) & (text[k] = "-") THEN INC(k) END;
    WHILE (k < length) & (IsDigit(text[k]) OR (text[k] = "*")) DO INC(k) END;
    RETURN k
  END VersionEnd;

  (* A VMS name from text[start]: nodes, device, directory, name, type and
     version, up to the first character that cannot continue it. FALSE for
     a directory with no closing bracket, or a character in one that no
     directory can have. *)
  PROCEDURE SplitVms(VAR text: ARRAY OF CHAR; start, length: LONGINT;
                     VAR parts: Parts; VAR end: LONGINT): BOOLEAN;
    VAR p, q: LONGINT; close: CHAR; more: BOOLEAN;
  BEGIN
    SetAll(parts, start);
    p := start;
    more := TRUE;
    WHILE more DO  (* nodes: NODE:: or NODE"access control":: *)
      q := WordEnd(text, p, length);
      IF (q > p) & (q < length) & (text[q] = 22X) THEN
        INC(q);
        WHILE (q < length) & (text[q] # 22X) DO INC(q) END;
        IF q < length THEN INC(q) ELSE q := p END
      END;
      IF (q > p) & (q + 1 < length) & (text[q] = ":") & (text[q + 1] = ":") THEN
        p := q + 2
      ELSE
        more := FALSE
      END
    END;
    parts.node.end := p;
    parts.device.start := p;
    q := WordEnd(text, p, length);
    IF (q > p) & (q < length) & (text[q] = ":") THEN p := q + 1 END;
    parts.device.end := p;
    parts.directory.start := p;
    IF (p < length) & ((text[p] = "[") OR (text[p] = "<")) THEN
      IF text[p] = "[" THEN close := "]" ELSE close := ">" END;
      q := p + 1;
      WHILE (q < length) & IsVmsDirectoryChar(text[q]) DO INC(q) END;
      IF (q < length) & (text[q] = close) THEN
        p := q + 1
      ELSE
        parts.directory.end := p;
        parts.name.start := p; parts.name.end := p;
        parts.extension := parts.name; parts.version := parts.name;
        end := p;
        RETURN FALSE
      END
    END;
    parts.directory.end := p;
    parts.name.start := p;
    WHILE (p < length) & IsVmsNameChar(text[p]) DO INC(p) END;
    parts.name.end := p;
    parts.extension.start := p;
    IF (p < length) & (text[p] = ".") THEN
      INC(p);
      WHILE (p < length) & IsVmsNameChar(text[p]) DO INC(p) END
    END;
    parts.extension.end := p;
    parts.version.start := p;
    IF (p < length) & (text[p] = ";") THEN
      p := VersionEnd(text, p + 1, length)
    ELSIF (p < length) & (text[p] = ".") & (parts.extension.end > parts.extension.start) THEN
      IF StartsVersion(text, p + 1, length) THEN p := VersionEnd(text, p + 1, length) END
    END;
    parts.version.end := p;
    end := p;
    RETURN TRUE
  END SplitVms;

  PROCEDURE SplitText(syntax: INTEGER; VAR text: ARRAY OF CHAR; start: LONGINT;
                      VAR parts: Parts; VAR end: LONGINT): BOOLEAN;
    VAR length, p: LONGINT; ok: BOOLEAN;
  BEGIN
    length := Length(text);
    ok := TRUE;
    IF (start < 0) OR (start > length) THEN
      SetAll(parts, 0); end := 0; ok := FALSE
    ELSIF syntax = vms THEN
      ok := SplitVms(text, start, length, parts, end)
    ELSIF syntax = windows THEN
      p := SplitWindowsDrive(text, start, length, parts);
      SplitPath(windows, text, p, length, parts, end)
    ELSIF syntax = unix THEN
      SetAll(parts, start);
      SplitPath(unix, text, start, length, parts, end)
    ELSE
      SetAll(parts, start); end := start; ok := FALSE
    END;
    RETURN ok
  END SplitText;

  (* Whether all of text splits. *)
  PROCEDURE SplitAll(syntax: INTEGER; VAR text: ARRAY OF CHAR; VAR parts: Parts): BOOLEAN;
    VAR end: LONGINT;
  BEGIN
    IF ~SplitText(syntax, text, 0, parts, end) THEN RETURN FALSE END;
    RETURN end = Length(text)
  END SplitAll;

  (* Splits path into its parts (5.2), returning FALSE if it is not a name
     in syntax: on VMS one with a directory not closed, or with a character
     no name can have; on Windows one with a control character or one of
     < > " | ? *. Every Unix name splits. *)
  PROCEDURE Split*(syntax: INTEGER; path: ARRAY OF CHAR; VAR parts: Parts): BOOLEAN;
  BEGIN
    RETURN SplitAll(syntax, path, parts)
  END Split;

  (* Splits the name that starts at text[start], stopping at the first
     character that cannot continue it and setting end to where that is:
     on VMS a "," or a space, say, though a node's quoted access-control
     string is skipped; on Windows what Split refuses; on Unix only the
     end of text. FALSE for what cannot be a name at all, such as a VMS
     directory not closed. *)
  PROCEDURE SplitFrom*(syntax: INTEGER; text: ARRAY OF CHAR; start: LONGINT;
                       VAR parts: Parts; VAR end: LONGINT): BOOLEAN;
  BEGIN
    RETURN SplitText(syntax, text, start, parts, end)
  END SplitFrom;

  (* Parts *)

  (* result := path[from..to-1] when path splits, with from the start of
     part first and to the end of part last (0 node, 1 device, 2
     directory, 3 name, 4 extension, 5 version). *)
  PROCEDURE CopyParts(syntax: INTEGER; VAR path: ARRAY OF CHAR; first, last: INTEGER;
                      VAR result: ARRAY OF CHAR): BOOLEAN;
    VAR parts: Parts; length, from, to: LONGINT;
  BEGIN
    length := -1;
    IF SplitAll(syntax, path, parts) THEN
      CASE first OF
        0: from := parts.node.start
      | 1: from := parts.device.start
      | 2: from := parts.directory.start
      | 3: from := parts.name.start
      | 4: from := parts.extension.start
      | 5: from := parts.version.start
      END;
      CASE last OF
        0: to := parts.node.end
      | 1: to := parts.device.end
      | 2: to := parts.directory.end
      | 3: to := parts.name.end
      | 4: to := parts.extension.end
      | 5: to := parts.version.end
      END;
      length := 0;
      AppendRange(result, length, path, from, to)
    END;
    RETURN Finish(result, length)
  END CopyParts;

  (* The node: VMS "NODE::", Windows "\\server"; "" on Unix. *)
  PROCEDURE NodePart*(syntax: INTEGER; path: ARRAY OF CHAR; VAR node: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN CopyParts(syntax, path, 0, 0, node)
  END NodePart;

  (* The node and device: "NODE::DUA1:", "C:", "\\server\share". *)
  PROCEDURE DevicePart*(syntax: INTEGER; path: ARRAY OF CHAR; VAR device: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN CopyParts(syntax, path, 0, 1, device)
  END DevicePart;

  (* The node, device and directory: "a/b/", "C:\x\", "DUA1:[A.B]". *)
  PROCEDURE DirectoryPart*(syntax: INTEGER; path: ARRAY OF CHAR; VAR dir: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN CopyParts(syntax, path, 0, 2, dir)
  END DirectoryPart;

  (* The name, extension and version: "x.tar.gz", "F.C;3". *)
  PROCEDURE NamePart*(syntax: INTEGER; path: ARRAY OF CHAR; VAR name: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN CopyParts(syntax, path, 3, 5, name)
  END NamePart;

  (* The name alone: "x.tar", "F", ".bashrc". *)
  PROCEDURE BaseName*(syntax: INTEGER; path: ARRAY OF CHAR; VAR base: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN CopyParts(syntax, path, 3, 3, base)
  END BaseName;

  (* The extension with its dot: ".gz"; "" for none, "." for an empty one. *)
  PROCEDURE Extension*(syntax: INTEGER; path: ARRAY OF CHAR; VAR ext: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN CopyParts(syntax, path, 4, 4, ext)
  END Extension;

  (* The VMS version with its ";" or ".": ";3", ".3", ";"; "" elsewhere. *)
  PROCEDURE Version*(syntax: INTEGER; path: ARRAY OF CHAR; VAR version: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN CopyParts(syntax, path, 5, 5, version)
  END Version;

  (* path without its version: all of it but on VMS. *)
  PROCEDURE WithoutVersion*(syntax: INTEGER; path: ARRAY OF CHAR; VAR result: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN CopyParts(syntax, path, 0, 4, result)
  END WithoutVersion;

  (* Whether ext is "", ".", or "." followed by characters that are neither
     "." nor a separator of syntax (on VMS ":", "[", "]", "<", ">" and
     ";"). *)
  PROCEDURE IsExtensionArgument(syntax: INTEGER; VAR ext: ARRAY OF CHAR): BOOLEAN;
    VAR k, length: LONGINT; c: CHAR;
  BEGIN
    length := Length(ext);
    IF length = 0 THEN RETURN TRUE END;
    IF ext[0] # "." THEN RETURN FALSE END;
    k := 1;
    WHILE k < length DO
      c := ext[k];
      IF c = "." THEN RETURN FALSE END;
      IF IsSeparator(syntax, c) THEN RETURN FALSE END;
      IF syntax = vms THEN
        CASE c OF
          ":", "[", "]", "<", ">", ";": RETURN FALSE
        ELSE
        END
      END;
      INC(k)
    END;
    RETURN TRUE
  END IsExtensionArgument;

  (* Whether path's extension is ext, ignoring case on Windows and VMS: ""
     asks for none, "." for an empty one. FALSE if ext is not one an
     argument may be. *)
  PROCEDURE HasExtension*(syntax: INTEGER; path, ext: ARRAY OF CHAR): BOOLEAN;
    VAR parts: Parts;
  BEGIN
    IF ~IsExtensionArgument(syntax, ext) THEN RETURN FALSE END;
    IF ~SplitAll(syntax, path, parts) THEN RETURN FALSE END;
    IF parts.extension.end - parts.extension.start # Length(ext) THEN RETURN FALSE END;
    RETURN SameRange(syntax, path, parts.extension.start, parts.extension.end, ext, 0)
  END HasExtension;

  (* Questions *)

  (* Whether the directory of the name split into parts starts at a root:
     "/" or "\" first; on Windows a share, whose directory is always
     rooted; on VMS "[" or "<" followed by anything but ".", "-", "]" or
     ">". *)
  PROCEDURE IsRootedParts(syntax: INTEGER; VAR text: ARRAY OF CHAR; VAR parts: Parts): BOOLEAN;
    VAR first, next: CHAR;
  BEGIN
    IF IsEmpty(parts.directory) THEN
      first := 0X
    ELSE
      first := text[parts.directory.start]
    END;
    IF syntax = unix THEN RETURN first = "/" END;
    IF syntax = windows THEN
      IF IsSeparator(windows, first) THEN RETURN TRUE END;
      IF IsEmpty(parts.node) THEN RETURN FALSE END;
      RETURN ~IsEmpty(parts.device)
    END;
    IF syntax = vms THEN
      IF (first = "[") OR (first = "<") THEN
        next := text[parts.directory.start + 1];
        CASE next OF
          ".", "-", "]", ">": RETURN FALSE
        ELSE RETURN TRUE
        END
      END
    END;
    RETURN FALSE
  END IsRootedParts;

  (* Whether path gives a device: never on Unix. *)
  PROCEDURE HasDevice*(syntax: INTEGER; path: ARRAY OF CHAR): BOOLEAN;
    VAR parts: Parts;
  BEGIN
    IF ~SplitAll(syntax, path, parts) THEN RETURN FALSE END;
    RETURN ~IsEmpty(parts.device)
  END HasDevice;

  (* Whether path's directory starts at a root: "/a", "\a", "C:\a",
     "\\server\share", "[A]"; not "C:a", "[.A]", "[-]" or "[]". *)
  PROCEDURE IsRooted*(syntax: INTEGER; path: ARRAY OF CHAR): BOOLEAN;
    VAR parts: Parts;
  BEGIN
    IF ~SplitAll(syntax, path, parts) THEN RETURN FALSE END;
    RETURN IsRootedParts(syntax, path, parts)
  END IsRooted;

  (* Whether path leaves nothing for the current device or directory to
     fill: on Windows and VMS it gives a device and is rooted, on Unix it
     is rooted. A VMS device that is a logical name may bring its own
     directory, which this cannot see. *)
  PROCEDURE IsComplete*(syntax: INTEGER; path: ARRAY OF CHAR): BOOLEAN;
    VAR parts: Parts;
  BEGIN
    IF ~SplitAll(syntax, path, parts) THEN RETURN FALSE END;
    IF (syntax # unix) & IsEmpty(parts.device) THEN RETURN FALSE END;
    RETURN IsRootedParts(syntax, path, parts)
  END IsComplete;

  (* Whether the name and extension and version are all empty. *)
  PROCEDURE HasNoLeaf(VAR parts: Parts): BOOLEAN;
  BEGIN
    RETURN parts.name.start = parts.version.end
  END HasNoLeaf;

  (* VMS directories *)

  (* Takes the VMS directory text[span] apart into dir: "" as [], the
     default directory. FALSE for an empty component or one of "-"s after
     the first, such as [A..B] or [A.-], or for more than
     vmsDirectoryLength characters. *)
  PROCEDURE ParseVmsDirectory(VAR text: ARRAY OF CHAR; span: Span; VAR dir: VmsDirectory): BOOLEAN;
    VAR k, end, componentLength: LONGINT; onlyMinus: BOOLEAN; c: CHAR;
  BEGIN
    dir.rooted := FALSE; dir.masterPrefix := FALSE; dir.rootedLogical := FALSE;
    dir.ups := 0; dir.length := 0; dir.components[0] := 0X;
    dir.open := "["; dir.close := "]";
    IF IsEmpty(span) THEN RETURN TRUE END;
    dir.open := text[span.start]; dir.close := text[span.end - 1];
    k := span.start + 1; end := span.end - 1;
    IF end - k > vmsDirectoryLength THEN RETURN FALSE END;
    IF k = end THEN RETURN TRUE END;
    IF text[k] = "-" THEN
      WHILE (k < end) & (text[k] = "-") DO INC(dir.ups); INC(k) END;
      IF k < end THEN
        IF text[k] # "." THEN RETURN FALSE END;
        INC(k);
        IF k = end THEN RETURN FALSE END
      END
    ELSIF text[k] = "." THEN
      INC(k);
      IF k = end THEN RETURN FALSE END
    ELSE
      dir.rooted := TRUE;
      IF (end - k >= 6) & SpanIsPrefix(text, k, "000000") THEN
        IF k + 6 = end THEN
          k := end
        ELSIF text[k + 6] = "." THEN
          dir.masterPrefix := TRUE; k := k + 7;
          IF k = end THEN RETURN FALSE END
        END
      END;
      IF (k < end) & (text[end - 1] = ".") THEN
        dir.rootedLogical := TRUE; DEC(end);
        IF k = end THEN RETURN FALSE END
      END
    END;
    componentLength := 0; onlyMinus := TRUE;
    WHILE k < end DO
      c := text[k];
      IF c = "." THEN
        IF componentLength = 0 THEN RETURN FALSE END;
        IF onlyMinus THEN RETURN FALSE END;
        componentLength := 0; onlyMinus := TRUE
      ELSE
        INC(componentLength);
        IF c # "-" THEN onlyMinus := FALSE END
      END;
      dir.components[dir.length] := c; INC(dir.length);
      INC(k)
    END;
    dir.components[dir.length] := 0X;
    IF dir.length > 0 THEN
      IF componentLength = 0 THEN RETURN FALSE END;
      IF onlyMinus THEN RETURN FALSE END
    END;
    RETURN TRUE
  END ParseVmsDirectory;

  (* How many components dir has, not counting a leading 000000. *)
  PROCEDURE VmsLevels(VAR dir: VmsDirectory): LONGINT;
    VAR k, levels: LONGINT;
  BEGIN
    levels := 0;
    IF dir.length > 0 THEN
      levels := 1;
      FOR k := 0 TO dir.length - 1 DO
        IF dir.components[k] = "." THEN INC(levels) END
      END
    END;
    RETURN levels
  END VmsLevels;

  (* Whether text[span] is a VMS directory component: 1 to 39 of a word's
     characters, not all "-". *)
  PROCEDURE IsVmsComponent(VAR text: ARRAY OF CHAR; span: Span): BOOLEAN;
    VAR k: LONGINT; onlyMinus: BOOLEAN;
  BEGIN
    IF IsEmpty(span) THEN RETURN FALSE END;
    IF span.end - span.start > vmsComponentLength THEN RETURN FALSE END;
    onlyMinus := TRUE;
    FOR k := span.start TO span.end - 1 DO
      IF ~IsVmsWordChar(text[k]) THEN RETURN FALSE END;
      IF text[k] # "-" THEN onlyMinus := FALSE END
    END;
    RETURN ~onlyMinus
  END IsVmsComponent;

  (* Adds the component text[span] to the end of dir: [] gives [.C],
     [000000] gives [C], [A.] gives [A.C]. FALSE if it is not a component
     or dir would be deeper than ODS-2 allows. *)
  PROCEDURE AddVmsComponent(VAR dir: VmsDirectory; VAR text: ARRAY OF CHAR; span: Span): BOOLEAN;
    VAR k: LONGINT;
  BEGIN
    IF ~IsVmsComponent(text, span) THEN RETURN FALSE END;
    IF dir.length + 1 + (span.end - span.start) > vmsDirectoryLength THEN RETURN FALSE END;
    IF dir.length > 0 THEN
      dir.components[dir.length] := "."; INC(dir.length)
    END;
    dir.rootedLogical := FALSE;
    FOR k := span.start TO span.end - 1 DO
      dir.components[dir.length] := text[k]; INC(dir.length)
    END;
    dir.components[dir.length] := 0X;
    RETURN VmsLevels(dir) <= vmsLevels
  END AddVmsComponent;

  (* Removes dir's last component, setting last to where it was in
     dir.components. FALSE if it has none. *)
  PROCEDURE RemoveVmsComponent(VAR dir: VmsDirectory; VAR last: Span): BOOLEAN;
    VAR k: LONGINT;
  BEGIN
    IF dir.length = 0 THEN RETURN FALSE END;
    k := dir.length;
    WHILE (k > 0) & (dir.components[k - 1] # ".") DO DEC(k) END;
    last.start := k; last.end := dir.length;
    IF k > 0 THEN DEC(k) END;
    dir.length := k;
    RETURN TRUE
  END RemoveVmsComponent;

  (* Appends dir, written with its own brackets. *)
  PROCEDURE AppendVmsDirectory(VAR result: ARRAY OF CHAR; VAR length: LONGINT; VAR dir: VmsDirectory);
    VAR k: LONGINT;
  BEGIN
    AppendChar(result, length, dir.open);
    IF dir.rooted THEN
      IF dir.length = 0 THEN
        AppendString(result, length, "000000")
      ELSE
        IF dir.masterPrefix THEN AppendString(result, length, "000000.") END;
        AppendRange(result, length, dir.components, 0, dir.length);
        IF dir.rootedLogical THEN AppendChar(result, length, ".") END
      END
    ELSE
      FOR k := 1 TO dir.ups DO AppendChar(result, length, "-") END;
      IF dir.length > 0 THEN
        AppendChar(result, length, ".");
        AppendRange(result, length, dir.components, 0, dir.length)
      END
    END;
    AppendChar(result, length, dir.close)
  END AppendVmsDirectory;

  (* The VMS directory (rooted or not) inside its brackets, without a
     leading 000000 or a trailing "." of a rooted logical name's root:
     from..to-1 of text. *)
  PROCEDURE VmsInside(VAR text: ARRAY OF CHAR; span: Span; VAR from, to: LONGINT);
  BEGIN
    IF IsEmpty(span) THEN
      from := span.start; to := span.start
    ELSE
      from := span.start + 1; to := span.end - 1;
      IF (to - from >= 6) & SpanIsPrefix(text, from, "000000") THEN
        IF to - from = 6 THEN
          from := to
        ELSIF text[from + 6] = "." THEN
          from := from + 7
        END
      END;
      IF (to > from) & (text[to - 1] = ".") THEN DEC(to) END
    END
  END VmsInside;

  (* More questions *)

  (* Whether dir names a device's root: "/", "C:\", "\", "\\server\share",
     "\\server\share\", "DEV:[000000]", "[000000]". *)
  PROCEDURE IsRoot*(syntax: INTEGER; dir: ARRAY OF CHAR): BOOLEAN;
    VAR parts: Parts; k: LONGINT;
  BEGIN
    IF ~SplitAll(syntax, dir, parts) THEN RETURN FALSE END;
    IF ~HasNoLeaf(parts) THEN RETURN FALSE END;
    IF syntax = unix THEN
      IF IsEmpty(parts.directory) THEN RETURN FALSE END;
      FOR k := parts.directory.start TO parts.directory.end - 1 DO
        IF dir[k] # "/" THEN RETURN FALSE END
      END;
      RETURN TRUE
    ELSIF syntax = windows THEN
      IF parts.directory.end - parts.directory.start = 1 THEN RETURN TRUE END;
      IF ~IsEmpty(parts.directory) THEN RETURN FALSE END;
      IF IsEmpty(parts.node) THEN RETURN FALSE END;
      RETURN ~IsEmpty(parts.device)
    ELSIF syntax = vms THEN
      RETURN SpanIs(dir, parts.directory, "[000000]")
    END;
    RETURN FALSE
  END IsRoot;

  (* Whether text[a..a+length-1] and other[b..b+length-1] are equal. *)
  PROCEDURE SameText(syntax: INTEGER; VAR text: ARRAY OF CHAR; a, aEnd: LONGINT;
                     VAR other: ARRAY OF CHAR; b, bEnd: LONGINT): BOOLEAN;
  BEGIN
    IF aEnd - a # bEnd - b THEN RETURN FALSE END;
    RETURN SameRange(syntax, text, a, aEnd, other, b)
  END SameText;

  (* Whether path is dir or names something inside it, at any depth: the
     same node and device, and dir's directory a prefix of path's, whole
     components only. On Unix and Windows a dir that ends in a name, "a/b",
     is taken as "a/b/"; on VMS dir may have no name. Lexical, as SameName
     is. *)
  PROCEDURE IsInDirectory*(syntax: INTEGER; dir, path: ARRAY OF CHAR): BOOLEAN;
    VAR d, p: Parts; dirFrom, dirTo, pathFrom, pathTo: LONGINT;
  BEGIN
    IF ~SplitAll(syntax, dir, d) THEN RETURN FALSE END;
    IF ~SplitAll(syntax, path, p) THEN RETURN FALSE END;
    IF ~SameText(syntax, dir, d.node.start, d.device.end, path, p.node.start, p.device.end) THEN
      RETURN FALSE
    END;
    IF IsRootedParts(syntax, dir, d) # IsRootedParts(syntax, path, p) THEN RETURN FALSE END;
    IF syntax = vms THEN
      IF ~HasNoLeaf(d) THEN RETURN FALSE END;
      VmsInside(dir, d.directory, dirFrom, dirTo);
      VmsInside(path, p.directory, pathFrom, pathTo);
      IF dirTo - dirFrom > pathTo - pathFrom THEN RETURN FALSE END;
      IF ~SameRange(syntax, dir, dirFrom, dirTo, path, pathFrom) THEN RETURN FALSE END;
      pathFrom := pathFrom + (dirTo - dirFrom);
      IF pathFrom = pathTo THEN RETURN TRUE END;
      IF dirTo = dirFrom THEN RETURN IsRootedParts(syntax, dir, d) OR (path[pathFrom] = ".") END;
      RETURN path[pathFrom] = "."
    END;
    (* Unix and Windows: dir's directory, then its leaf as a component *)
    dirFrom := d.directory.start; dirTo := d.directory.end;
    pathFrom := p.directory.start; pathTo := p.version.end;
    IF dirTo - dirFrom > pathTo - pathFrom THEN RETURN FALSE END;
    IF ~SameRange(syntax, dir, dirFrom, dirTo, path, pathFrom) THEN RETURN FALSE END;
    IF HasNoLeaf(d) THEN RETURN TRUE END;
    pathFrom := pathFrom + (dirTo - dirFrom);
    dirFrom := d.name.start; dirTo := d.version.end;
    IF dirTo - dirFrom > pathTo - pathFrom THEN RETURN FALSE END;
    IF ~SameRange(syntax, dir, dirFrom, dirTo, path, pathFrom) THEN RETURN FALSE END;
    pathFrom := pathFrom + (dirTo - dirFrom);
    IF pathFrom = pathTo THEN RETURN TRUE END;
    RETURN IsSeparator(syntax, path[pathFrom])
  END IsInDirectory;

  (* Whether a and b are the same name as the syntax compares them: Windows
     and VMS ignore case, Windows takes "/" as "\", VMS "<" and ">" as "["
     and "]". Lexical: a logical name and what it stands for differ. *)
  PROCEDURE SameName*(syntax: INTEGER; a, b: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN SameText(syntax, a, 0, Length(a), b, 0, Length(b))
  END SameName;

  (* Whether name[from..to-1] is one of Windows's reserved device names. *)
  PROCEDURE IsWindowsDevice(VAR name: ARRAY OF CHAR; from, to: LONGINT): BOOLEAN;
    VAR span: Span; c: CHAR;
  BEGIN
    span.start := from; span.end := to;
    IF to - from = 3 THEN
      IF SpanIs(name, span, "CON") THEN RETURN TRUE END;
      IF SpanIs(name, span, "PRN") THEN RETURN TRUE END;
      IF SpanIs(name, span, "AUX") THEN RETURN TRUE END;
      RETURN SpanIs(name, span, "NUL")
    ELSIF to - from = 4 THEN
      c := name[from + 3];
      IF (c < "1") OR (c > "9") THEN RETURN FALSE END;
      span.end := from + 3;
      IF SpanIs(name, span, "COM") THEN RETURN TRUE END;
      RETURN SpanIs(name, span, "LPT")
    ELSIF to - from = 6 THEN
      RETURN SpanIs(name, span, "CONIN$")
    ELSIF to - from = 7 THEN
      RETURN SpanIs(name, span, "CONOUT$")
    END;
    RETURN FALSE
  END IsWindowsDevice;

  (* Whether name is a file's own name and extension that syntax accepts.
     Unix: not "", ".", "..", nor with a "/". Windows: as Python's
     ntpath.isreserved does not reserve it, so no control character, none
     of < > : " | ? * / \, no trailing "." or space, and not a device name
     (CON, PRN, AUX, NUL, COM1-9, LPT1-9, CONIN$, CONOUT$), whatever
     follows its first dot. VMS (ODS-2): 1 to 39 characters before an
     optional "." and up to 39 after it, of A-Z a-z 0-9 $ _ -. *)
  PROCEDURE IsValidName*(syntax: INTEGER; name: ARRAY OF CHAR): BOOLEAN;
    VAR k, length, dot, stem: LONGINT; c: CHAR;
  BEGIN
    length := Length(name);
    IF length = 0 THEN RETURN FALSE END;
    IF syntax = unix THEN
      FOR k := 0 TO length - 1 DO
        IF name[k] = "/" THEN RETURN FALSE END
      END;
      IF name = "." THEN RETURN FALSE END;
      RETURN name # ".."
    ELSIF syntax = windows THEN
      FOR k := 0 TO length - 1 DO
        c := name[k];
        IF ~IsWindowsNameChar(c) THEN RETURN FALSE END;
        IF (c = ":") OR (c = "/") OR (c = "\") THEN RETURN FALSE END
      END;
      c := name[length - 1];
      IF (c = ".") OR (c = " ") THEN RETURN FALSE END;
      stem := 0;
      WHILE (stem < length) & (name[stem] # ".") DO INC(stem) END;
      WHILE (stem > 0) & (name[stem - 1] = " ") DO DEC(stem) END;
      RETURN ~IsWindowsDevice(name, 0, stem)
    ELSIF syntax = vms THEN
      dot := -1;
      FOR k := 0 TO length - 1 DO
        c := name[k];
        IF c = "." THEN
          IF dot >= 0 THEN RETURN FALSE END;
          dot := k
        ELSIF ~IsVmsWordChar(c) THEN
          RETURN FALSE
        END
      END;
      IF dot < 0 THEN RETURN length <= vmsComponentLength END;
      IF length = 1 THEN RETURN FALSE END;
      IF dot > vmsComponentLength THEN RETURN FALSE END;
      RETURN length - dot - 1 <= vmsComponentLength
    END;
    RETURN FALSE
  END IsValidName;

  (* Whether device is a device as syntax writes one: Windows a drive
     letter and ":"; VMS an optional "_", then letters, digits, "$" and
     "_", then ":". Never on Unix. *)
  PROCEDURE IsValidDevice*(syntax: INTEGER; device: ARRAY OF CHAR): BOOLEAN;
    VAR k, length: LONGINT; c: CHAR;
  BEGIN
    length := Length(device);
    IF syntax = windows THEN
      IF length # 2 THEN RETURN FALSE END;
      IF ~IsLetter(device[0]) THEN RETURN FALSE END;
      RETURN device[1] = ":"
    ELSIF syntax = vms THEN
      IF length < 2 THEN RETURN FALSE END;
      IF device[length - 1] # ":" THEN RETURN FALSE END;
      k := 0;
      IF device[0] = "_" THEN k := 1 END;
      IF k = length - 1 THEN RETURN FALSE END;
      WHILE k < length - 1 DO
        c := device[k];
        IF ~IsLetter(c) & ~IsDigit(c) & (c # "$") & (c # "_") THEN RETURN FALSE END;
        INC(k)
      END;
      RETURN TRUE
    END;
    RETURN FALSE
  END IsValidDevice;

  (* What separates the directories of a search path: ":" on Unix, ";" on
     Windows, "," on VMS. *)
  PROCEDURE ListSeparator*(syntax: INTEGER): CHAR;
    VAR c: CHAR;
  BEGIN
    IF syntax = windows THEN c := ";"
    ELSIF syntax = vms THEN c := ","
    ELSE c := ":"
    END;
    RETURN c
  END ListSeparator;

  (* The device that discards what is written to it: "/dev/null", "NUL",
     "NLA0:". *)
  PROCEDURE NullDevice*(syntax: INTEGER; VAR name: ARRAY OF CHAR): BOOLEAN;
    VAR length: LONGINT;
  BEGIN
    length := 0;
    IF syntax = windows THEN AppendString(name, length, "NUL")
    ELSIF syntax = vms THEN AppendString(name, length, "NLA0:")
    ELSE AppendString(name, length, "/dev/null")
    END;
    RETURN Finish(name, length)
  END NullDevice;

  (* Building *)

  (* Appends text[span] if it is not empty, else other[otherSpan]. *)
  PROCEDURE AppendEither(VAR result: ARRAY OF CHAR; VAR length: LONGINT;
                         VAR text: ARRAY OF CHAR; span: Span;
                         VAR other: ARRAY OF CHAR; otherSpan: Span);
  BEGIN
    IF IsEmpty(span) THEN
      AppendSpan(result, length, other, otherSpan)
    ELSE
      AppendSpan(result, length, text, span)
    END
  END AppendEither;

  (* Merge's work, on names already split. *)
  PROCEDURE MergeParts(syntax: INTEGER; VAR name: ARRAY OF CHAR; VAR n: Parts;
                       VAR defaults: ARRAY OF CHAR; VAR d: Parts;
                       VAR result: ARRAY OF CHAR): BOOLEAN;
    VAR length: LONGINT; first: CHAR;
  BEGIN
    length := 0;
    IF syntax = vms THEN
      IF ~IsEmpty(n.node) THEN
        AppendRange(result, length, name, n.node.start, n.version.end);
        RETURN Finish(result, length)
      END;
      AppendSpan(result, length, defaults, d.node);
      AppendEither(result, length, name, n.device, defaults, d.device);
      AppendEither(result, length, name, n.directory, defaults, d.directory)
    ELSE
      IF IsEmpty(n.directory) THEN first := 0X ELSE first := name[n.directory.start] END;
      IF (n.node.start # n.device.end)
         & ~SameText(syntax, name, n.node.start, n.device.end, defaults, d.node.start, d.device.end) THEN
        (* another device: nothing from the defaults' directory *)
        AppendRange(result, length, name, n.node.start, n.directory.end)
      ELSE
        IF n.node.start # n.device.end THEN
          AppendRange(result, length, name, n.node.start, n.device.end)
        ELSE
          AppendRange(result, length, defaults, d.node.start, d.device.end)
        END;
        IF ~IsSeparator(syntax, first) THEN AppendSpan(result, length, defaults, d.directory) END;
        AppendSpan(result, length, name, n.directory)
      END
    END;
    AppendEither(result, length, name, n.name, defaults, d.name);
    AppendEither(result, length, name, n.extension, defaults, d.extension);
    AppendEither(result, length, name, n.version, defaults, d.version);
    RETURN Finish(result, length)
  END MergeParts;

  (* Fills in what name leaves out from defaults (5.3), as the syntax does.
     VMS, as RMS: a name with a node is kept as it is; otherwise the node,
     device, directory, name, extension and version each come from name
     if it gives them, else from defaults (a bare ";", the most recent
     version, is a version: "FOO;" with ".OBJ;5" gives "FOO.OBJ;"), and
     a relative directory in name stays relative. Unix: a rooted directory in name replaces
     defaults', and a relative one is added to it. Windows: as Unix, and
     a name on another device than defaults' takes nothing of defaults'
     directory. On every syntax the name and extension are filled one by
     one, so "foo" with "/a/x.c" gives "/a/foo.c". *)
  PROCEDURE Merge*(syntax: INTEGER; name, defaults: ARRAY OF CHAR; VAR result: ARRAY OF CHAR): BOOLEAN;
    VAR n, d: Parts;
  BEGIN
    IF ~SplitAll(syntax, name, n) THEN RETURN Finish(result, -1) END;
    IF ~SplitAll(syntax, defaults, d) THEN RETURN Finish(result, -1) END;
    RETURN MergeParts(syntax, name, n, defaults, d, result)
  END Merge;

  (* Appends dir in the form to which a name can be added: Unix adds "/"
     unless dir is "" or ends in one; Windows adds "\" unless dir is "" or
     ends in "\", "/" or ":"; VMS takes dir as it is after ":", "]" or ">",
     adds ":" to a bare logical name, and refuses anything else, setting
     length to -1. *)
  PROCEDURE AppendDirectoryForm(syntax: INTEGER; VAR result: ARRAY OF CHAR; VAR length: LONGINT;
                                VAR dir: ARRAY OF CHAR);
    VAR dirLength, k: LONGINT; last: CHAR;
  BEGIN
    dirLength := Length(dir);
    AppendRange(result, length, dir, 0, dirLength);
    IF dirLength > 0 THEN
      last := dir[dirLength - 1];
      IF syntax = unix THEN
        IF last # "/" THEN AppendChar(result, length, "/") END
      ELSIF syntax = windows THEN
        IF ~IsSeparator(windows, last) & (last # ":") THEN AppendChar(result, length, "\") END
      ELSIF (last # ":") & (last # "]") & (last # ">") THEN
        FOR k := 0 TO dirLength - 1 DO
          IF ~IsVmsWordChar(dir[k]) THEN length := -1 END
        END;
        AppendChar(result, length, ":")
      END
    END
  END AppendDirectoryForm;

  (* Adds the relative VMS directory r to dir, as RMS reads [-]: each "-"
     takes away one of dir's components. FALSE above a device's root, or
     above a rooted logical name's. *)
  PROCEDURE JoinVmsDirectories(VAR dir: VmsDirectory; VAR r: VmsDirectory): BOOLEAN;
    VAR k: LONGINT; last: Span;
  BEGIN
    FOR k := 1 TO r.ups DO
      IF RemoveVmsComponent(dir, last) THEN
        IF dir.rootedLogical THEN RETURN FALSE END
      ELSIF dir.rooted THEN
        RETURN FALSE
      ELSE
        INC(dir.ups)
      END
    END;
    IF r.length > 0 THEN
      IF dir.length + 1 + r.length > vmsDirectoryLength THEN RETURN FALSE END;
      IF dir.length > 0 THEN dir.components[dir.length] := "."; INC(dir.length) END;
      FOR k := 0 TO r.length - 1 DO dir.components[dir.length] := r.components[k]; INC(dir.length) END;
      dir.components[dir.length] := 0X;
      dir.rootedLogical := FALSE
    END;
    RETURN TRUE
  END JoinVmsDirectories;

  (* path := name in directory dir (5.3): dir is put in the form a name can
     follow (AppendDirectoryForm), and name added to it. A name that gives
     a node, a device or a rooted directory is merged with that form
     instead (Merge): on Windows "C:\a" with "D:x" gives "D:x" and with
     "\x" "C:\x". On VMS a name with a node or a device is the path as it
     is, since a logical name may bring its own directory: "DUA1:[A]" with
     "SYS$LOGIN:X.COM" gives "SYS$LOGIN:X.COM". On VMS a relative directory in name is joined to
     dir's: "[X]" with "[.A]F" gives "[X.A]F", with "[-]F" "[000000]F". *)
  PROCEDURE MakePath*(syntax: INTEGER; dir, name: ARRAY OF CHAR; VAR path: ARRAY OF CHAR): BOOLEAN;
    VAR n, d: Parts; length: LONGINT; form: ARRAY workLength OF CHAR;
      formDir, nameDir: VmsDirectory;
  BEGIN
    IF ~SplitAll(syntax, name, n) THEN RETURN Finish(path, -1) END;
    length := 0;
    IF (n.node.start # n.device.end) OR IsRootedParts(syntax, name, n) THEN
      IF (syntax = vms) & (n.node.start # n.device.end) THEN
        AppendRange(path, length, name, 0, Length(name))
      ELSIF syntax = unix THEN
        AppendRange(path, length, name, 0, Length(name))
      ELSE
        AppendDirectoryForm(syntax, form, length, dir);
        IF ~Finish(form, length) THEN RETURN Finish(path, -1) END;
        IF ~SplitAll(syntax, form, d) THEN RETURN Finish(path, -1) END;
        RETURN MergeParts(syntax, name, n, form, d, path)
      END
    ELSIF (syntax = vms) & ~IsEmpty(n.directory) THEN
      AppendDirectoryForm(syntax, form, length, dir);
      IF ~Finish(form, length) THEN RETURN Finish(path, -1) END;
      IF ~SplitAll(syntax, form, d) THEN RETURN Finish(path, -1) END;
      length := 0;
      AppendRange(path, length, form, d.node.start, d.device.end);
      IF IsEmpty(d.directory) THEN
        AppendRange(path, length, name, n.directory.start, n.version.end)
      ELSE
        IF ~ParseVmsDirectory(form, d.directory, formDir) THEN RETURN Finish(path, -1) END;
        IF ~ParseVmsDirectory(name, n.directory, nameDir) THEN RETURN Finish(path, -1) END;
        IF ~JoinVmsDirectories(formDir, nameDir) THEN RETURN Finish(path, -1) END;
        AppendVmsDirectory(path, length, formDir);
        AppendRange(path, length, name, n.name.start, n.version.end)
      END
    ELSE
      AppendDirectoryForm(syntax, path, length, dir);
      AppendRange(path, length, name, 0, Length(name))
    END;
    RETURN Finish(path, length)
  END MakePath;

  (* result := path relative to directory dir, for shorter names in
     messages (5.3; Common Lisp enough-namestring, Python relpath): if
     path is inside dir (IsInDirectory), what follows dir's directory,
     with a VMS directory left made relative: "/a/b" with "/a/b/c/f.c"
     gives "c/f.c", "DUA1:[A]" with "DUA1:[A.B.C]F.C;3" gives
     "[.B.C]F.C;3", and dir itself gives "". Otherwise path with its node
     and device taken away when they are dir's and its directory is
     rooted ("C:\a" with "C:\x\f" gives "\x\f", "DUA1:[A]" with
     "DUA1:[X]F" gives "[X]F"), or else path as it is. There are no ".."
     or "-": a name outside dir keeps its own directory. When path is
     complete or inside dir, MakePath(dir, result) is path again, the
     same name as SameName compares them. FALSE if path or dir does not
     split, or, as in MakePath, if a VMS dir has a name ("DUA1:[A]F.C"). *)
  PROCEDURE RelativeName*(syntax: INTEGER; path, dir: ARRAY OF CHAR; VAR result: ARRAY OF CHAR): BOOLEAN;
    VAR p, d: Parts; length, dirFrom, dirTo, pathFrom, pathTo: LONGINT;
  BEGIN
    IF ~SplitAll(syntax, path, p) THEN RETURN Finish(result, -1) END;
    IF ~SplitAll(syntax, dir, d) THEN RETURN Finish(result, -1) END;
    IF (syntax = vms) & ~HasNoLeaf(d) THEN RETURN Finish(result, -1) END;
    length := 0;
    IF IsInDirectory(syntax, dir, path) THEN
      IF syntax = vms THEN
        VmsInside(dir, d.directory, dirFrom, dirTo);
        VmsInside(path, p.directory, pathFrom, pathTo);
        pathFrom := pathFrom + (dirTo - dirFrom);
        IF pathFrom < pathTo THEN
          IF path[pathFrom] = "." THEN INC(pathFrom) END;
          AppendString(result, length, "[.");
          AppendRange(result, length, path, pathFrom, pathTo);
          AppendChar(result, length, "]")
        END;
        AppendRange(result, length, path, p.name.start, p.version.end)
      ELSE
        pathFrom := p.directory.start + (d.directory.end - d.directory.start);
        IF ~HasNoLeaf(d) THEN pathFrom := pathFrom + (d.version.end - d.name.start) END;
        WHILE (pathFrom < p.version.end) & IsSeparator(syntax, path[pathFrom]) DO INC(pathFrom) END;
        AppendRange(result, length, path, pathFrom, p.version.end)
      END
    ELSIF (p.node.start # p.device.end) & IsRootedParts(syntax, path, p)
        & SameText(syntax, path, p.node.start, p.device.end, dir, d.node.start, d.device.end) THEN
      AppendRange(result, length, path, p.device.end, p.version.end)
    ELSE
      AppendRange(result, length, path, 0, Length(path))
    END;
    RETURN Finish(result, length)
  END RelativeName;

  (* Whether result's leaf, from start, splits into a name of nameLength
     characters followed by the extension ext and then versionLength more:
     what was put together came apart the same way. *)
  PROCEDURE SplitsAs(syntax: INTEGER; VAR result: ARRAY OF CHAR; start, nameLength: LONGINT;
                     VAR ext: ARRAY OF CHAR; versionLength: LONGINT): BOOLEAN;
    VAR parts: Parts;
  BEGIN
    IF ~SplitAll(syntax, result, parts) THEN RETURN FALSE END;
    IF parts.name.start # start THEN RETURN FALSE END;
    IF parts.name.end - parts.name.start # nameLength THEN RETURN FALSE END;
    IF parts.extension.end - parts.extension.start # Length(ext) THEN RETURN FALSE END;
    RETURN parts.version.end - parts.version.start = versionLength
  END SplitsAs;

  (* path := the file base with extension ext in directory dir: MakePath
     of dir and base followed by ext. FALSE if ext is not one an argument
     may be, or if base and ext do not come apart again as base and ext
     (a base with a separator or a dot where it would be taken for an
     extension, or "" with an extension on Unix and Windows). *)
  PROCEDURE Compose*(syntax: INTEGER; dir, base, ext: ARRAY OF CHAR; VAR path: ARRAY OF CHAR): BOOLEAN;
    VAR length, start: LONGINT;
  BEGIN
    IF ~IsExtensionArgument(syntax, ext) THEN RETURN Finish(path, -1) END;
    length := 0;
    AppendDirectoryForm(syntax, path, length, dir);
    start := length;
    AppendString(path, length, base);
    AppendString(path, length, ext);
    IF ~Finish(path, length) THEN RETURN FALSE END;
    IF ~SplitsAs(syntax, path, start, Length(base), ext, 0) THEN RETURN Finish(path, -1) END;
    RETURN TRUE
  END Compose;

  (* result := path with its extension replaced by ext (5.3): "" takes it
     away, "." leaves an empty one. The node, device, directory, name and
     version stay. FALSE if ext is not one an argument may be, or if the
     result would not split with ext as its extension: a path with no
     name on Unix and Windows, say. *)
  PROCEDURE ReplaceExtension*(syntax: INTEGER; path, ext: ARRAY OF CHAR; VAR result: ARRAY OF CHAR): BOOLEAN;
    VAR parts: Parts; length: LONGINT;
  BEGIN
    IF ~IsExtensionArgument(syntax, ext) THEN RETURN Finish(result, -1) END;
    IF ~SplitAll(syntax, path, parts) THEN RETURN Finish(result, -1) END;
    length := 0;
    AppendRange(result, length, path, parts.node.start, parts.name.end);
    AppendString(result, length, ext);
    AppendSpan(result, length, path, parts.version);
    IF ~Finish(result, length) THEN RETURN FALSE END;
    IF ~SplitsAs(syntax, result, parts.name.start, parts.name.end - parts.name.start, ext,
                 parts.version.end - parts.version.start) THEN
      RETURN Finish(result, -1)
    END;
    RETURN TRUE
  END ReplaceExtension;

  (* Whether text[from..to-1], a Unix or Windows directory component, is
     one SubDirectory may add. *)
  PROCEDURE IsPlainComponent(syntax: INTEGER; VAR text: ARRAY OF CHAR; from, to: LONGINT): BOOLEAN;
    VAR k: LONGINT;
  BEGIN
    IF to = from THEN RETURN FALSE END;
    IF (to - from <= 2) & (text[from] = ".") THEN
      IF to - from = 1 THEN RETURN FALSE END;
      IF text[from + 1] = "." THEN RETURN FALSE END
    END;
    FOR k := from TO to - 1 DO
      IF IsSeparator(syntax, text[k]) THEN RETURN FALSE END;
      IF ~ContinuesName(syntax, text[k]) THEN RETURN FALSE END
    END;
    RETURN TRUE
  END IsPlainComponent;

  (* Splits a VMS directory name, one with no file name: FALSE if text is
     not one, or has no directory and parsed is FALSE only for that. *)
  PROCEDURE SplitVmsDirectory(VAR text: ARRAY OF CHAR; VAR parts: Parts; VAR dir: VmsDirectory): BOOLEAN;
  BEGIN
    IF ~SplitAll(vms, text, parts) THEN RETURN FALSE END;
    IF ~HasNoLeaf(parts) THEN RETURN FALSE END;
    RETURN ParseVmsDirectory(text, parts.directory, dir)
  END SplitVmsDirectory;

  (* result := the name of directory name inside directory dir (5.3).
     Unix "a/b" with "c" gives "a/b/c/", Windows "C:" with "c" gives
     "C:c\", VMS "DEV:[A.B]" with "C" gives "DEV:[A.B.C]", "[]" or ""
     gives "[.C]", "[000000]" gives "[C]". FALSE for a name that is not a
     single directory component or not a valid name (IsValidName: on
     Windows "CON" or "a:b"; on VMS 1 to 39 of A-Z a-z 0-9 $ _ -), for
     a bare VMS device ("DEV:" may be a logical name that brings its own
     directory), and past ODS-2's eight levels. *)
  PROCEDURE SubDirectory*(syntax: INTEGER; dir, name: ARRAY OF CHAR; VAR result: ARRAY OF CHAR): BOOLEAN;
    VAR parts: Parts; d: VmsDirectory; span: Span; length: LONGINT;
  BEGIN
    length := 0;
    IF syntax = vms THEN
      IF ~SplitVmsDirectory(dir, parts, d) THEN RETURN Finish(result, -1) END;
      IF IsEmpty(parts.directory) & (parts.node.start # parts.device.end) THEN
        RETURN Finish(result, -1)
      END;
      span.start := 0; span.end := Length(name);
      IF ~AddVmsComponent(d, name, span) THEN RETURN Finish(result, -1) END;
      AppendRange(result, length, dir, parts.node.start, parts.device.end);
      AppendVmsDirectory(result, length, d)
    ELSIF ~IsPlainComponent(syntax, name, 0, Length(name)) THEN
      length := -1
    ELSIF ~IsValidName(syntax, name) THEN
      length := -1
    ELSE
      IF ~SplitAll(syntax, dir, parts) THEN RETURN Finish(result, -1) END;
      AppendDirectoryForm(syntax, result, length, dir);
      AppendString(result, length, name);
      IF syntax = unix THEN AppendChar(result, length, "/") ELSE AppendChar(result, length, "\") END
    END;
    RETURN Finish(result, length)
  END SubDirectory;

  (* Where the part of a Unix or Windows path after its node and device
     starts, or -1 if it does not split. *)
  PROCEDURE PathStart(syntax: INTEGER; VAR path: ARRAY OF CHAR): LONGINT;
    VAR parts: Parts;
  BEGIN
    IF ~SplitAll(syntax, path, parts) THEN RETURN -1 END;
    RETURN parts.device.end
  END PathStart;

  (* file := the name of the file that is directory dir in its parent
     (5.3). Unix and Windows take away a trailing separator, leaving a
     root as it is: "a/b/" gives "a/b", "/" gives "/". VMS: "DEV:[A.B]"
     gives "DEV:[A]B.DIR;1", "[A]" gives "[000000]A.DIR;1", "[000000]"
     gives "[000000]000000.DIR;1", "[.A]" "[]A.DIR;1". FALSE for "", and
     on VMS where the parent's name is not in the text: "[]", "[-]", a
     bare device, a rooted logical name's root "[A.]". A concealed
     device's "ROOT:[000000]" cannot be told from a device's root, so it
     gets the device root's answer. *)
  PROCEDURE DirectoryFile*(syntax: INTEGER; dir: ARRAY OF CHAR; VAR file: ARRAY OF CHAR): BOOLEAN;
    VAR parts: Parts; d: VmsDirectory; last: Span; length, start, end: LONGINT;
  BEGIN
    length := 0;
    IF syntax = vms THEN
      IF ~SplitVmsDirectory(dir, parts, d) THEN RETURN Finish(file, -1) END;
      IF IsEmpty(parts.directory) OR d.rootedLogical THEN RETURN Finish(file, -1) END;
      AppendRange(file, length, dir, parts.node.start, parts.device.end);
      IF d.rooted & (d.length = 0) THEN
        AppendVmsDirectory(file, length, d);
        AppendString(file, length, "000000")
      ELSIF RemoveVmsComponent(d, last) THEN
        AppendVmsDirectory(file, length, d);
        AppendRange(file, length, d.components, last.start, last.end)
      ELSE
        RETURN Finish(file, -1)
      END;
      AppendString(file, length, ".DIR;1")
    ELSE
      start := PathStart(syntax, dir);
      end := Length(dir);
      IF (start < 0) OR (end = 0) THEN RETURN Finish(file, -1) END;
      WHILE (end > start) & IsSeparator(syntax, dir[end - 1]) DO DEC(end) END;
      IF end = start THEN  (* a root, or a device alone *)
        end := Length(dir);
        IF end > start THEN end := start + 1 END
      END;
      AppendRange(file, length, dir, 0, end)
    END;
    RETURN Finish(file, length)
  END DirectoryFile;

  (* dir := the name of directory file as a directory, DirectoryFile's
     reverse (5.3). Unix and Windows add a separator unless there is one
     already, or, on Windows, file ends in a drive's ":". VMS takes only a
     name of extension ".DIR" (in any case) and version ";1", ".1" or none:
     "DEV:[A]B.DIR;1" gives "DEV:[A.B]", "[000000]A.DIR" gives "[A]",
     "[000000]000000.DIR;1" gives "[000000]", "A.DIR" gives "[.A]". FALSE
     for "", and on VMS for a device with no directory, which
     SubDirectory refuses too. *)
  PROCEDURE AsDirectory*(syntax: INTEGER; file: ARRAY OF CHAR; VAR dir: ARRAY OF CHAR): BOOLEAN;
    VAR parts: Parts; d: VmsDirectory; length, fileLength: LONGINT; last: CHAR;
  BEGIN
    length := 0;
    fileLength := Length(file);
    IF syntax = vms THEN
      IF ~SplitAll(vms, file, parts) THEN RETURN Finish(dir, -1) END;
      IF ~SpanIs(file, parts.extension, ".DIR") THEN RETURN Finish(dir, -1) END;
      IF ~IsEmpty(parts.version) & ~SpanIs(file, parts.version, ";1")
         & ~SpanIs(file, parts.version, ".1") THEN
        RETURN Finish(dir, -1)
      END;
      IF IsEmpty(parts.directory) & (parts.node.start # parts.device.end) THEN
        RETURN Finish(dir, -1)
      END;
      IF ~ParseVmsDirectory(file, parts.directory, d) THEN RETURN Finish(dir, -1) END;
      IF IsEmpty(parts.directory) THEN d.rooted := FALSE END;
      AppendRange(dir, length, file, parts.node.start, parts.device.end);
      IF ~(d.rooted & (d.length = 0) & SpanIs(file, parts.name, "000000")) THEN
        IF ~AddVmsComponent(d, file, parts.name) THEN RETURN Finish(dir, -1) END
      END;
      AppendVmsDirectory(dir, length, d)
    ELSE
      IF (fileLength = 0) OR (PathStart(syntax, file) < 0) THEN RETURN Finish(dir, -1) END;
      AppendRange(dir, length, file, 0, fileLength);
      last := file[fileLength - 1];
      IF syntax = unix THEN
        IF last # "/" THEN AppendChar(dir, length, "/") END
      ELSIF ~IsSeparator(windows, last) & (last # ":") THEN
        AppendChar(dir, length, "\")
      END
    END;
    RETURN Finish(dir, length)
  END AsDirectory;

  (* parent := the directory that holds directory dir, found from the text
     alone (5.3). Unix "a/b/" (or "a/b") gives "a/", "a/" gives "./",
     "/a/" gives "/"; Windows the same with its separators, after the
     drive or share: "C:\a\" gives "C:\", "C:a\" "C:.\". VMS: "DEV:[A.B]"
     gives "DEV:[A]", "[A]" gives "[000000]", "[.A]" gives "[]", "[]"
     gives "[-]", "[-]" "[--]". FALSE at a root, for "" or a bare device,
     for a last component "." or "..", and for a rooted logical name's
     root. On Unix this is the parent by name, which a symbolic link can
     make another directory than the system's "..". *)
  PROCEDURE ParentDirectory*(syntax: INTEGER; dir: ARRAY OF CHAR; VAR parent: ARRAY OF CHAR): BOOLEAN;
    VAR parts: Parts; d: VmsDirectory; last: Span; length, start, end, from: LONGINT;
  BEGIN
    length := 0;
    IF syntax = vms THEN
      IF ~SplitVmsDirectory(dir, parts, d) THEN RETURN Finish(parent, -1) END;
      IF IsEmpty(parts.directory) OR d.rootedLogical THEN RETURN Finish(parent, -1) END;
      IF ~RemoveVmsComponent(d, last) THEN
        IF d.rooted THEN RETURN Finish(parent, -1) END;
        INC(d.ups)
      END;
      AppendRange(parent, length, dir, parts.node.start, parts.device.end);
      AppendVmsDirectory(parent, length, d)
    ELSE
      start := PathStart(syntax, dir);
      IF start < 0 THEN RETURN Finish(parent, -1) END;
      end := Length(dir);
      WHILE (end > start) & IsSeparator(syntax, dir[end - 1]) DO DEC(end) END;
      from := end;
      WHILE (from > start) & ~IsSeparator(syntax, dir[from - 1]) DO DEC(from) END;
      IF from = end THEN RETURN Finish(parent, -1) END;  (* a root, or nothing *)
      IF (end - from <= 2) & (dir[from] = ".") THEN
        IF end - from = 1 THEN RETURN Finish(parent, -1) END;
        IF dir[from + 1] = "." THEN RETURN Finish(parent, -1) END
      END;
      IF from > start THEN
        AppendRange(parent, length, dir, 0, from)
      ELSE
        AppendRange(parent, length, dir, 0, start);
        AppendChar(parent, length, ".");
        IF syntax = unix THEN AppendChar(parent, length, "/") ELSE AppendChar(parent, length, "\") END
      END
    END;
    RETURN Finish(parent, length)
  END ParentDirectory;

END FileNames.
