MODULE Diagnostics;

  (* Error reporting with source positions (line and column are 1-based).
     Reset* records the name of the file currently being compiled so
     every subsequent Error* call can prefix its message with it, matching
     the conventional "file:line:column: error: message" compiler format.
     Warning severity is a natural later addition once multi-file
     compilation (PLAN.md Phase 7) needs it.

     PLAN.md Phase 7 exports fileName* (previously private): while
     SemanticActions.CheckModule recursively resolves an IMPORTed
     module's .sym file, errors inside it must be attributed to that
     .sym file's own name, not the outer module being compiled - but
     Reset* also zeroes errorCount, which must keep accumulating across
     the whole (possibly nested) resolution. Callers doing this save the
     current fileName (COPY, since two independently-declared ARRAY OF
     CHAR locals are not "the same type" and so not `:=`-assignable),
     overwrite it for the nested call, then COPY it back - deliberately
     not a new Reset-like procedure, since a plain exported field already
     supports exactly this save/restore shape with no new API surface.

     Errors go to standard error (Phase 11 D11), as gcc's and clang's do,
     so that a command's own output on standard output (a dump, an
     interface) stays apart from them. *)

  IMPORT Err;

  CONST
    (* room for a path an import-path directory makes, not just a module's
       file name (ModuleInterface.pathBufferLength is 1324) *)
    fileNameLength* = 1399;

  VAR
    errorCount*: INTEGER;
    (* the last error reported, so the same one is not reported twice in a
       row: a variable initializer is checked once for each variable of its
       list (Phase 11 A23), and its errors are the same each time *)
    lastLine, lastColumn: INTEGER;
    lastMessage: ARRAY 800 OF CHAR;
    lastFileName: ARRAY fileNameLength + 1 OF CHAR;
    fileName*: ARRAY fileNameLength + 1 OF CHAR;
    (* poc -strict (Phase 11 B2, decided with the user 2026-09-25): TRUE
       while the module named on the command line is checked, so that
       NotInReport reports each use of a construct beyond Oberon2.pdf in
       its source. FALSE for everything read on its behalf - an imported
       module's source, a .sym file - since what an import uses is not the
       strict module's own text. Here rather than in SemanticActions
       because PredeclaredProcedures, which SemanticActions calls, needs it
       too. *)
    strict*: BOOLEAN;
    (* poc -verbose, given once (1) or twice (2; "Ongoing implementation
       enhancements" 18): at 1, ReportFile names each Oberon source and
       .sym file poc reads or writes, at 2 ReportCommand also prints each
       command it runs, before running it. Here, as strict is, so that the
       front end, both back ends and the driver can all report. *)
    verbosity*: INTEGER;
    (* poc -check -index after a parse error (PLAN.md item 25, step 3d):
       the semantic check of what parsed still runs, for the index, but its
       messages are not printed, since many would be about the parser's
       placeholders. They are still counted, so that the checker's own
       tests of errorCount work as always; the driver restores the count
       afterwards. *)
    silent*: BOOLEAN;

  (* suffix appended to s, cut to s's length: for building a message *)
  PROCEDURE AppendText*(VAR s: ARRAY OF CHAR; suffix: ARRAY OF CHAR);
    VAR i, j: LONGINT;
  BEGIN
    i := 0; WHILE s[i] # 0X DO INC(i) END;
    j := 0;
    WHILE (suffix[j] # 0X) & (i < LEN(s) - 1) DO s[i] := suffix[j]; INC(i); INC(j) END;
    s[i] := 0X
  END AppendText;

  PROCEDURE Error*(line, column: INTEGER; message: ARRAY OF CHAR);
  BEGIN
    IF (line = lastLine) & (column = lastColumn) & (message = lastMessage) & (fileName = lastFileName) THEN
      RETURN
    END;
    lastLine := line; lastColumn := column;
    COPY(message, lastMessage); COPY(fileName, lastFileName);
    INC(errorCount);
    IF silent THEN RETURN END;
    Err.String(fileName); Err.Char(":");
    Err.Int(line, 0); Err.Char(":"); Err.Int(column, 0);
    Err.String(": error: "); Err.String(message); Err.Ln
  END Error;

  (* An error that names what it is about (Phase 13 step 2): "message:
     detail", as "undeclared identifier: Ot" *)
  PROCEDURE ErrorAbout*(line, column: INTEGER; message, detail: ARRAY OF CHAR);
    VAR text: ARRAY 800 OF CHAR;
  BEGIN
    COPY(message, text); AppendText(text, ": "); AppendText(text, detail);
    Error(line, column, text)
  END ErrorAbout;

  (* More about the error just reported, at line:column: "note:", as gcc and
     clang have it; not counted as an error (Phase 12 step 2e: where an
     import that was not found was looked for) *)
  PROCEDURE Note*(line, column: INTEGER; message: ARRAY OF CHAR);
  BEGIN
    IF silent THEN RETURN END;
    Err.String(fileName);
    IF line > 0 THEN (* line 0: about no place in a file (poc -show-module) *)
      Err.Char(":"); Err.Int(line, 0); Err.Char(":"); Err.Int(column, 0)
    END;
    Err.String(": note: "); Err.String(message); Err.Ln
  END Note;

  (* Under -strict: the construct at line:column, described by what (such
     as "HUGEINT" or "an external procedure"), is poc's extension, not
     Oberon2.pdf's; an error. Otherwise nothing. *)
  PROCEDURE NotInReport*(line, column: INTEGER; what: ARRAY OF CHAR);
    VAR message: ARRAY 256 OF CHAR; i: INTEGER;
    PROCEDURE Append(text: ARRAY OF CHAR);
      VAR k: INTEGER;
    BEGIN
      k := 0;
      WHILE (text[k] # 0X) & (i < LEN(message) - 1) DO message[i] := text[k]; INC(i); INC(k) END;
      message[i] := 0X
    END Append;
  BEGIN
    IF strict THEN
      i := 0; message[0] := 0X;
      Append(what); Append(" is not in the Oberon-2 report (-strict)");
      Error(line, column, message)
    END
  END NotInReport;

  PROCEDURE Reset*(name: ARRAY OF CHAR);
  BEGIN
    (* Appendix A's "assignment compatible" rule 6 only covers a *string
       constant*, not a general ARRAY OF CHAR value (name is an open-array
       formal, not a literal) - real voc accepts "fileName := name" anyway
       as an extension, but poc's own bootstrap-era source must stay
       strict Oberon2.pdf (PLAN.md's "Constraint"), so this uses the
       report's own predeclared COPY instead (§10.3). Found by the Phase 7
       self-check milestone rejecting this exact line. *)
    COPY(name, fileName);
    errorCount := 0
  END Reset;

  (* Under -verbose: "poc: <action> <path>", as "poc: reading
     lib/Texts.Mod", on standard error *)
  PROCEDURE ReportFile*(action, path: ARRAY OF CHAR);
  BEGIN
    IF verbosity >= 1 THEN
      Err.String("poc: "); Err.String(action); Err.String(" "); Err.String(path); Err.Ln
    END
  END ReportFile;

  (* "poc: cannot make a file name of <name> in <dir>", on standard
     error: Directories could not join them, the result too long or not a
     name the host takes *)
  PROCEDURE CannotName*(dir, name: ARRAY OF CHAR);
  BEGIN
    Err.String("poc: cannot make a file name of "); Err.String(name);
    Err.String(" in "); Err.String(dir); Err.Ln
  END CannotName;

  (* Under -verbose -verbose: command, as poc is about to run it, on
     standard error *)
  PROCEDURE ReportCommand*(command: ARRAY OF CHAR);
  BEGIN
    IF verbosity >= 2 THEN Err.String(command); Err.Ln END
  END ReportCommand;

BEGIN
  errorCount := 0; strict := FALSE; verbosity := 0; silent := FALSE;
  fileName := ""
END Diagnostics.
