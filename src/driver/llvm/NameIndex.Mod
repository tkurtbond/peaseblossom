MODULE NameIndex;
(* poc -check -index: what each name in the module named refers to, for a
   language server (pocls, whose PLAN.md is where this was designed:
   "Phase B"). Start sets the checker's hooks (SymbolTable.recordInsert,
   SemanticActions.recordUse), which record each declaration and each use
   of a declared name while the module is checked (not while an import's
   .sym is: SemanticActions.importDepth), and Finish writes them to
   standard output, a line each, after this first line:

     poc-index 1

   then, with L C a line and a column as poc's messages give them (from 1,
   a column counting bytes):

     decl L C kind name mark scope [module]
       kind: const type var param proc module; mark: "*" exported, "-"
       exported read-only, "." not; scope: "@L:C", the name of the
       procedure it is declared in, or "-" for the module; module: the
       module an import names, when it is a module's
     decl L C method T.name mark -
       a type-bound procedure of T
     use L C text target
       text: the name as written, "x" or "M.x"; target: "@L:C", the
       declaration of something in this module, or "M.x", something an
       import declares, M the module's own name
     range L C endL endC
       the procedure whose name is at L C ends with the END at endL endC

   A procedure declared forward ("PROCEDURE ^ P") is declared where its
   body is; the forward declaration's name is a use of it.

   A procedure's name, at L C, is where it is. Any other declaration's L C
   is where its name is or before it, where poc has its construct (a
   receiver's "("), and a use's too (a WITH guard's is its WITH, a type
   guard's its "("): the name is the first one so spelled at or after it.
   A name predeclared, or one in a record (a field, a type-bound
   procedure), has no use yet.

   Only the LLVM driver has this module; src/driver/no-llvm's, which poc
   for VAX/VMS is built with, says it is not there (Available). *)

  IMPORT Out, Names, SyntaxTree, SymbolTable, SemanticActions;

  CONST
    (* a Record's kind, in the order of those at one position *)
    declKind = 0; useKind = 1; procKind = 2; paramKind = 3;
    forwardKind = 4; (* a forward declaration's name, written as a use *)
    (* a WITH guard's variable may be narrowed inside another's *)
    maxNarrowing = 64;

  TYPE
    Record = POINTER TO RecordDesc;
    RecordDesc = RECORD
      kind, line, column: INTEGER;
      obj: SymbolTable.Object; (* declKind, useKind *)
      module: SymbolTable.Object; (* useKind: the import a qualifier names, or NIL *)
      scope: SymbolTable.Scope; (* declKind *)
      qualifier, name: Names.Name; (* useKind: as written *)
      proc: SyntaxTree.ProcDeclNode (* procKind, forwardKind *)
    END;
    Records = POINTER TO ARRAY OF Record;

    List = RECORD
      items: Records;
      count: INTEGER
    END;

  VAR
    records, procs, params: List;

  PROCEDURE Available*(): BOOLEAN;
  BEGIN
    RETURN TRUE
  END Available;

  PROCEDURE Add(VAR list: List; r: Record);
    VAR bigger: Records; i: INTEGER;
  BEGIN
    IF list.items = NIL THEN NEW(list.items, 256)
    ELSIF list.count = LEN(list.items^) THEN
      NEW(bigger, 2 * LEN(list.items^));
      FOR i := 0 TO list.count - 1 DO bigger[i] := list.items[i] END;
      list.items := bigger
    END;
    list.items[list.count] := r; INC(list.count)
  END Add;

  PROCEDURE NewRecord(kind, line, column: INTEGER): Record;
    VAR r: Record;
  BEGIN
    NEW(r); r.kind := kind; r.line := line; r.column := column;
    r.obj := NIL; r.module := NIL; r.scope := NIL;
    r.qualifier := NIL; r.name := NIL; r.proc := NIL;
    RETURN r
  END NewRecord;

  PROCEDURE RecordInsert(scope: SymbolTable.Scope; obj: SymbolTable.Object);
    VAR r: Record;
  BEGIN
    IF (obj.declLine > 0) & (SemanticActions.importDepth = 0) THEN
      r := NewRecord(declKind, obj.declLine, obj.declColumn);
      r.obj := obj; r.scope := scope;
      Add(records, r)
    END
  END RecordInsert;

  PROCEDURE RecordUse(line, column: INTEGER; qualifier, name: Names.Name;
                      module, obj: SymbolTable.Object);
    VAR r: Record;
  BEGIN
    IF ((module # NIL) OR (obj.declLine > 0)) (* not predeclared *)
       & (SemanticActions.importDepth = 0) THEN
      r := NewRecord(useKind, line, column);
      r.qualifier := qualifier; r.name := name; r.module := module; r.obj := obj;
      Add(records, r)
    END
  END RecordUse;

  PROCEDURE Start*;
  BEGIN
    records.items := NIL; records.count := 0;
    procs.items := NIL; procs.count := 0;
    params.items := NIL; params.count := 0;
    SymbolTable.recordInsert := RecordInsert;
    SemanticActions.recordUse := RecordUse
  END Start;

  (* ---- Sorting and finding, by position ---- *)

  PROCEDURE Before(a, b: Record): BOOLEAN;
  BEGIN
    RETURN (a.line < b.line)
      OR (a.line = b.line) & ((a.column < b.column) OR (a.column = b.column) & (a.kind < b.kind))
  END Before;

  (* a merge sort, which keeps those at one position in the order they
     came *)
  PROCEDURE Sort(VAR list: List);
    VAR from, to, swap: Records; width, low, middle, high, i, j, k: INTEGER;
  BEGIN
    IF list.count < 2 THEN RETURN END;
    from := list.items; NEW(to, LEN(from^));
    width := 1;
    WHILE width < list.count DO
      low := 0;
      WHILE low < list.count DO
        middle := low + width; IF middle > list.count THEN middle := list.count END;
        high := middle + width; IF high > list.count THEN high := list.count END;
        i := low; j := middle; k := low;
        WHILE k < high DO
          IF (j >= high) OR (i < middle) & ~Before(from[j], from[i]) THEN
            to[k] := from[i]; INC(i)
          ELSE
            to[k] := from[j]; INC(j)
          END;
          INC(k)
        END;
        low := high
      END;
      swap := from; from := to; to := swap;
      width := 2 * width
    END;
    list.items := from
  END Sort;

  (* the index of the first record at line, column or after it *)
  PROCEDURE Search(VAR list: List; line, column: INTEGER): INTEGER;
    VAR low, high, middle: INTEGER; r: Record;
  BEGIN
    low := 0; high := list.count;
    WHILE low < high DO
      middle := (low + high) DIV 2; r := list.items[middle];
      IF (r.line < line) OR (r.line = line) & (r.column < column) THEN low := middle + 1
      ELSE high := middle
      END
    END;
    RETURN low
  END Search;

  (* the record of kind at line, column (and named name, unless it is
     NIL), or NIL *)
  PROCEDURE Find(VAR list: List; kind, line, column: INTEGER; name: Names.Name): Record;
    VAR i: INTEGER; r: Record;
  BEGIN
    i := Search(list, line, column);
    WHILE i < list.count DO
      r := list.items[i];
      IF (r.line # line) OR (r.column # column) THEN RETURN NIL END;
      IF (r.kind = kind) & ((name = NIL) OR (r.name = name)) THEN RETURN r END;
      INC(i)
    END;
    RETURN NIL
  END Find;

  (* ---- The procedures, from the tree ---- *)

  PROCEDURE AddProcedures(decls: SyntaxTree.DeclSeqNode);
    VAR d: SyntaxTree.ProcDeclNode; r: Record; section: SyntaxTree.FPSectionNode;
      ident: SyntaxTree.IdentDefNode;
  BEGIN
    IF decls = NIL THEN RETURN END;
    d := decls.procDecls;
    WHILE d # NIL DO
      r := NewRecord(procKind, d.line, d.column); r.proc := d; Add(procs, r);
      IF d.receiver # NIL THEN
        Add(params, NewRecord(paramKind, d.receiver.line, d.receiver.column))
      END;
      IF d.formals # NIL THEN
        section := d.formals.sections;
        WHILE section # NIL DO
          ident := section.names;
          WHILE ident # NIL DO
            Add(params, NewRecord(paramKind, ident.line, ident.column));
            ident := ident.next
          END;
          section := section.next
        END
      END;
      AddProcedures(d.declarations);
      d := d.next
    END
  END AddProcedures;

  (* ---- Writing ---- *)

  PROCEDURE WritePosition(line, column: INTEGER);
  BEGIN
    Out.Int(line, 0); Out.Char(" "); Out.Int(column, 0)
  END WritePosition;

  PROCEDURE WriteAt(line, column: INTEGER);
  BEGIN
    Out.Char("@"); Out.Int(line, 0); Out.Char(":"); Out.Int(column, 0)
  END WriteAt;

  PROCEDURE WriteMark(exported, readOnly: BOOLEAN);
  BEGIN
    IF ~exported THEN Out.String(" .")
    ELSIF readOnly THEN Out.String(" -")
    ELSE Out.String(" *")
    END
  END WriteMark;

  (* the body of d, a procedure declared forward without a receiver: the
     procedure after it in its block so named, not forward; or NIL *)
  PROCEDURE Body(d: SyntaxTree.ProcDeclNode): SyntaxTree.ProcDeclNode;
    VAR b: SyntaxTree.ProcDeclNode;
  BEGIN
    b := d.next;
    WHILE (b # NIL) & ((b.name.name # d.name.name) OR (b.receiver # NIL) OR b.isForward) DO
      b := b.next
    END;
    RETURN b
  END Body;

  (* obj's declaration, a procedure's at its name (its body's, if it was
     declared forward) *)
  PROCEDURE DeclaredAt(obj: SymbolTable.Object; VAR line, column: INTEGER);
    VAR p: Record; d: SyntaxTree.ProcDeclNode;
  BEGIN
    line := obj.declLine; column := obj.declColumn;
    IF obj.class = SymbolTable.procClass THEN
      p := Find(procs, procKind, line, column, NIL);
      IF p # NIL THEN
        d := p.proc;
        IF d.isForward & (d.receiver = NIL) & (Body(d) # NIL) THEN d := Body(d) END;
        line := d.name.line; column := d.name.column
      END
    END
  END DeclaredAt;

  (* the variable a WITH guard narrows, when obj is its narrowed copy,
     declared where the guard is (SemanticActions.CheckWithGuardBody), with
     the import it is qualified by, if it is; else obj *)
  PROCEDURE Unnarrowed(VAR obj, module: SymbolTable.Object);
    VAR guard: Record; n: INTEGER; done: BOOLEAN;
  BEGIN
    n := 0; done := FALSE;
    WHILE ~done & (n < maxNarrowing) DO
      guard := NIL;
      IF (module = NIL) & (obj.class = SymbolTable.varClass) THEN
        guard := Find(records, useKind, obj.declLine, obj.declColumn, obj.name)
      END;
      IF (guard # NIL) & (guard.obj # obj) THEN obj := guard.obj; module := guard.module
      ELSE done := TRUE
      END;
      INC(n)
    END
  END Unnarrowed;

  PROCEDURE WriteDecl(r: Record);
    VAR obj: SymbolTable.Object; line, column: INTEGER; proc: SyntaxTree.ProcDeclNode;
  BEGIN
    obj := r.obj;
    IF (obj.class = SymbolTable.varClass) & (Find(records, useKind, r.line, r.column, obj.name) # NIL) THEN
      RETURN (* a WITH guard's narrowed copy (Unnarrowed) *)
    END;
    Out.String("decl "); WritePosition(r.line, r.column); Out.Char(" ");
    CASE obj.class OF
      SymbolTable.constClass: Out.String("const")
    | SymbolTable.typeClass: Out.String("type")
    | SymbolTable.varClass:
        IF (r.scope.enclosingProc # NIL) & (Find(params, paramKind, r.line, r.column, NIL) # NIL) THEN
          Out.String("param")
        ELSE
          Out.String("var")
        END
    | SymbolTable.procClass: Out.String("proc")
    | SymbolTable.moduleClass: Out.String("module")
    END;
    Out.Char(" "); Out.String(obj.name^);
    WriteMark(obj.exported, obj.readOnly);
    proc := r.scope.enclosingProc;
    IF proc = NIL THEN Out.String(" -")
    ELSE Out.Char(" "); WriteAt(proc.name.line, proc.name.column)
    END;
    IF (obj.class = SymbolTable.moduleClass) & (obj.realModuleName # NIL) THEN
      Out.Char(" "); Out.String(obj.realModuleName^)
    END;
    Out.Ln
  END WriteDecl;

  PROCEDURE WriteUse(r: Record);
    VAR obj, module: SymbolTable.Object; line, column: INTEGER;
  BEGIN
    obj := r.obj; module := r.module;
    Unnarrowed(obj, module);
    Out.String("use "); WritePosition(r.line, r.column); Out.Char(" ");
    IF r.qualifier # NIL THEN Out.String(r.qualifier^); Out.Char(".") END;
    Out.String(r.name^); Out.Char(" ");
    IF module # NIL THEN
      Out.String(module.realModuleName^); Out.Char("."); Out.String(obj.name^)
    ELSE
      DeclaredAt(obj, line, column); WriteAt(line, column)
    END;
    Out.Ln
  END WriteUse;

  (* whether r is a use already recorded: a name looked up twice where it
     is, as CheckDesignator and then CheckProcedureValue do *)
  PROCEDURE Repeated(i: INTEGER): BOOLEAN;
    VAR r, s: Record;
  BEGIN
    r := records.items[i]; DEC(i);
    WHILE i >= 0 DO
      s := records.items[i];
      IF (s.line # r.line) OR (s.column # r.column) THEN RETURN FALSE END;
      IF (s.kind = r.kind) & (s.name = r.name) & (s.qualifier = r.qualifier) THEN RETURN TRUE END;
      DEC(i)
    END;
    RETURN FALSE
  END Repeated;

  PROCEDURE WriteForward(r: Record);
    VAR b: SyntaxTree.ProcDeclNode;
  BEGIN
    b := Body(r.proc);
    Out.String("use "); WritePosition(r.line, r.column); Out.Char(" ");
    Out.String(r.proc.name.name^); Out.Char(" "); WriteAt(b.name.line, b.name.column); Out.Ln
  END WriteForward;

  PROCEDURE WriteProcedure(d: SyntaxTree.ProcDeclNode);
  BEGIN
    IF (d.receiver # NIL) & ~d.isForward THEN
      Out.String("decl "); WritePosition(d.name.line, d.name.column);
      Out.String(" method "); Out.String(d.receiver.typeName^); Out.Char(".");
      Out.String(d.name.name^);
      WriteMark(d.name.exportMark # SyntaxTree.exportNone, FALSE);
      Out.String(" -"); Out.Ln
    END;
    IF d.endLine > 0 THEN
      Out.String("range "); WritePosition(d.name.line, d.name.column);
      Out.Char(" "); WritePosition(d.endLine, d.endColumn); Out.Ln
    END
  END WriteProcedure;

  (* writes the index of module, just checked, and takes the hooks away *)
  PROCEDURE Finish*(module: SyntaxTree.ModuleNode);
    VAR i: INTEGER; r: Record; line, column: INTEGER; d: SyntaxTree.ProcDeclNode;
  BEGIN
    SymbolTable.recordInsert := NIL;
    SemanticActions.recordUse := NIL;
    AddProcedures(module.declarations);
    Sort(procs); Sort(params);
    (* a procedure's declaration where its name is, before sorting *)
    FOR i := 0 TO records.count - 1 DO
      r := records.items[i];
      IF (r.kind = declKind) & (r.obj.class = SymbolTable.procClass) THEN
        DeclaredAt(r.obj, line, column); r.line := line; r.column := column
      END
    END;
    FOR i := 0 TO procs.count - 1 DO
      d := procs.items[i].proc;
      IF d.isForward & (d.receiver = NIL) & (Body(d) # NIL) THEN
        r := NewRecord(forwardKind, d.name.line, d.name.column); r.proc := d;
        Add(records, r)
      END
    END;
    Sort(records);
    Out.String("poc-index 1"); Out.Ln;
    FOR i := 0 TO records.count - 1 DO
      r := records.items[i];
      IF r.kind = declKind THEN WriteDecl(r)
      ELSIF r.kind = forwardKind THEN WriteForward(r)
      ELSIF ~Repeated(i) THEN WriteUse(r)
      END
    END;
    FOR i := 0 TO procs.count - 1 DO WriteProcedure(procs.items[i].proc) END;
    records.items := NIL; procs.items := NIL; params.items := NIL
  END Finish;

END NameIndex.
