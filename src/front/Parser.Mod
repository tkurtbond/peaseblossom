MODULE Parser;

  (* Recursive-descent parser for Oberon-2 (Oberon2.pdf, Appendix B).
     One private procedure per grammar production, each named to match the
     production it recognizes; SemanticActions.Mod supplies the tree nodes.
     Only ParseModule and the Parser state itself are exported - Poc.Mod's
     driver code never needs the individual production parsers.

     Two deliberate Phase 2 simplifications, both noted where they matter
     below, since resolving them properly needs information this phase
     doesn't have yet (a symbol table, Phase 3's SymbolTable.Mod):

     1. Qualident-vs-selector ambiguity: "a.b" is a qualified identifier
        (module "a", export "b") if "a" names an imported module, and
        otherwise a field/element selection on a plain designator "a".
        Resolved here using only the current module's IMPORT list (already
        fully parsed before any qualident can occur) - correct except when
        a local declaration shadows an import alias, which Phase 3 will
        need to re-check once real scoping exists.

     2. Type-guard-vs-call ambiguity: Designator's own grammar has a
        "(" Qualident ")" selector alternative (an inline type guard, as in
        "t.left(CenterNode).name"), but Factor and Statement separately
        allow a trailing "(" [ExprList] ")" (a call) after any designator -
        the same token can start either, and telling them apart in general
        needs to know whether the designator denotes a procedure or a
        pointer/record variable. PLAN.md Phase 5 resolves this for a
        *terminal* guard/IS once real symbol information exists
        (SemanticActions.Mod's LookupBareTypeName/CheckDesignatorExpr):
        every "(...)" that ends a designator (nothing selector-shaped
        follows) still parses uniformly as call arguments there, and
        semantic checking decides after the fact whether the sole
        argument was really a type name.

        A *mid-chain* guard (t(CenterTree).subnode) needs the parser
        itself to disambiguate, since nothing later ever gets a chance to
        reinterpret a selector that already has more selectors chained
        after it. ParseDesignator's selector loop resolves this
        syntactically, with no symbol-table lookup needed: Factor's own
        grammar (Designator [ActualParameters]) guarantees ActualParameters
        can never be followed by another selector, so whenever "(" Qualident
        ")" is immediately followed by another selector token
        ("." "[" "^" "("), it cannot be anything other than a guard;
        nor when it is followed by ":=", since a call is not a variable
        and only an assignment's target can stand there (v(S) := t) -
        TryParseGuardSelector below commits to a GuardSelector node in
        exactly those situations (checkpointing the parser state and
        rolling back to try ActualParameters instead for every other
        shape: multiple/complex arguments, or a lone Qualident with
        nothing selector-shaped after it, which stays simplification 2's
        existing terminal case, untouched). GuardSelector previously went
        unused for exactly this reason - see AGENTS.md and PLAN.md's
        "Type guards in designators" for the fuller history.

     PLAN.md Phase 6 adds one small, unambiguous grammar addition rather
     than resolving either simplification above: a "[" right after
     PROCEDURE (before any Receiver/IdentDef) introduces the already-
     decided external-procedure-declaration attribute (AGENTS.md,
     "External procedures") - ParseDeclSeq's procedure loop checks for it
     the same way it already checks for "^" (isForward), and
     ParseExternalAttribute parses the "[" string [ "," string ] "]"
     itself. *)

  IMPORT Names, Lexer, Diagnostics, SyntaxTree, SemanticActions;

  TYPE
    Alias = POINTER TO AliasDesc;
    AliasDesc = RECORD
      name: Names.Name;
      next: Alias
    END;

    Parser* = RECORD
      scanner: Lexer.Scanner;
      current: Lexer.Token;
      aliases: Alias; (* local names the current module's IMPORT list bound,
                         used to resolve the qualident/selector ambiguity
                         above; see simplification 1 *)
      (* the text is a .sym file (InitInterfaceParser), where a record
         field's initializer is written "f: T := .." (ParseFieldList) *)
      interfaceText: BOOLEAN;
      (* Phase 14: a set constructor ParseLiteralElement has already read,
         "{1} + ...", which the next ParseFactor returns instead of reading
         a factor (and before which ParseSimpleExpr reads no sign) *)
      pendingFactor: SyntaxTree.ExprNode;
      (* a syntax error was reported and no token has been taken since as
         what the grammar expected: a further syntax error is not
         reported, so one mistake gives one message (Report, Skip) *)
      recovering: BOOLEAN
    END;

  (* the next token, the current one having been taken as what the
     grammar expected there *)
  PROCEDURE Advance(VAR p: Parser);
  BEGIN
    Lexer.NextToken(p.scanner, p.current); p.recovering := FALSE
  END Advance;

  (* past a token that is not what the grammar expected: no end to
     recovering *)
  PROCEDURE Skip(VAR p: Parser);
  BEGIN
    Lexer.NextToken(p.scanner, p.current)
  END Skip;

  (* a syntax error at the current token, unless one was reported and
     nothing has been read right since *)
  PROCEDURE Report(VAR p: Parser; message: ARRAY OF CHAR);
  BEGIN
    IF ~p.recovering THEN
      Diagnostics.Error(p.current.line, p.current.column, message);
      p.recovering := TRUE
    END
  END Report;

  (* Where the parser picks up again after a syntax error: a token that
     begins or ends a declaration sequence, a statement sequence or a
     module's parts. The parser never skips one of these to find the
     token it expected, so that a missing ";" before BEGIN does not take
     the BEGIN with it. *)
  PROCEDURE IsStop(kind: INTEGER): BOOLEAN;
  BEGIN
    RETURN (kind = Lexer.beginKeyword) OR (kind = Lexer.endKeyword)
      OR (kind = Lexer.procedureKeyword) OR (kind = Lexer.constKeyword)
      OR (kind = Lexer.typeKeyword) OR (kind = Lexer.varKeyword)
      OR (kind = Lexer.importKeyword) OR (kind = Lexer.elseKeyword)
      OR (kind = Lexer.elsifKeyword) OR (kind = Lexer.untilKeyword)
      OR (kind = Lexer.verticalBar) OR (kind = Lexer.eof)
  END IsStop;

  PROCEDURE BeginsStatement(kind: INTEGER): BOOLEAN;
  BEGIN
    RETURN (kind = Lexer.ident) OR (kind = Lexer.ifKeyword)
      OR (kind = Lexer.caseKeyword) OR (kind = Lexer.whileKeyword)
      OR (kind = Lexer.repeatKeyword) OR (kind = Lexer.forKeyword)
      OR (kind = Lexer.loopKeyword) OR (kind = Lexer.withKeyword)
      OR (kind = Lexer.exitKeyword) OR (kind = Lexer.returnKeyword)
  END BeginsStatement;

  (* After a syntax error, the token that should have been there is taken
     to be missing, and the current one is kept, when it is one the parser
     can go on from: a name, a statement's keyword or a stop token (IsStop).
     Any other is skipped: a stray one, when the token expected follows
     it, which is then taken, or else a wrong one in its place. *)
  PROCEDURE KeepAfterError(kind: INTEGER): BOOLEAN;
  BEGIN
    RETURN BeginsStatement(kind) OR IsStop(kind)
  END KeepAfterError;

  (* past at least one token, up to a stop token (IsStop) or, if
     atSemicolon, a ";" *)
  PROCEDURE SkipTo(VAR p: Parser; atSemicolon: BOOLEAN);
  BEGIN
    REPEAT Skip(p)
    UNTIL IsStop(p.current.kind) OR atSemicolon & (p.current.kind = Lexer.semicolon)
  END SkipTo;

  PROCEDURE ExpectToken(VAR p: Parser; kind: INTEGER; message: ARRAY OF CHAR);
  BEGIN
    IF p.current.kind = kind THEN
      Advance(p)
    ELSE
      Report(p, message);
      IF ~KeepAfterError(p.current.kind) THEN
        Skip(p);
        IF p.current.kind = kind THEN Advance(p) END
      END
    END
  END ExpectToken;

  (* a block whose END names another: "message: END Q, not END P"; nothing
     when the END or the block has no name, which ExpectIdent has reported
     (bug 30; Names.missing since step 3 of PLAN.md item 25) *)
  PROCEDURE ReportEndName(line, column: INTEGER; message: ARRAY OF CHAR;
                          endName, name: Names.Name);
    VAR what: ARRAY 520 OF CHAR; (* two identifiers and the words *)
  BEGIN
    IF (endName = NIL) OR (name = NIL) OR (endName = Names.missing) OR (name = Names.missing) THEN
      RETURN
    END;
    what := "END "; Diagnostics.AppendText(what, endName^);
    Diagnostics.AppendText(what, ", not END "); Diagnostics.AppendText(what, name^);
    Diagnostics.ErrorAbout(line, column, message, what)
  END ReportEndName;

  PROCEDURE ExpectIdent(VAR p: Parser; VAR name: Names.Name);
  BEGIN
    IF p.current.kind = Lexer.ident THEN
      name := Names.Intern(p.current.lexeme); Advance(p)
    ELSE
      name := Names.missing;
      Report(p, "expected an identifier");
      IF ~KeepAfterError(p.current.kind) THEN Skip(p) END
    END
  END ExpectIdent;

  PROCEDURE IsAddOp(kind: INTEGER): BOOLEAN;
  BEGIN
    RETURN (kind = Lexer.plus) OR (kind = Lexer.minus) OR (kind = Lexer.orKeyword)
  END IsAddOp;

  PROCEDURE IsMulOp(kind: INTEGER): BOOLEAN;
  BEGIN
    RETURN (kind = Lexer.times) OR (kind = Lexer.slash)
         OR (kind = Lexer.divKeyword) OR (kind = Lexer.modKeyword)
         OR (kind = Lexer.ampersand)
  END IsMulOp;

  PROCEDURE IsRelation(kind: INTEGER): BOOLEAN;
  BEGIN
    RETURN (kind = Lexer.equal) OR (kind = Lexer.notEqual)
         OR (kind = Lexer.less) OR (kind = Lexer.lessEqual)
         OR (kind = Lexer.greater) OR (kind = Lexer.greaterEqual)
         OR (kind = Lexer.inKeyword) OR (kind = Lexer.isKeyword)
  END IsRelation;

  PROCEDURE IsKnownAlias(VAR p: Parser; name: Names.Name): BOOLEAN;
    VAR a: Alias;
  BEGIN
    a := p.aliases;
    WHILE (a # NIL) & (a.name # name) DO a := a.next END;
    RETURN a # NIL
  END IsKnownAlias;

  PROCEDURE AddAlias(VAR p: Parser; name: Names.Name);
    VAR a: Alias;
  BEGIN
    NEW(a); a.name := name; a.next := p.aliases; p.aliases := a
  END AddAlias;

  PROCEDURE ParseQualident(VAR p: Parser; VAR qualifier, name: Names.Name);
    VAR first: Names.Name;
  BEGIN
    ExpectIdent(p, first);
    IF (p.current.kind = Lexer.period) & IsKnownAlias(p, first) THEN
      Advance(p);
      ExpectIdent(p, name);
      qualifier := first
    ELSE
      qualifier := NIL;
      name := first
    END
  END ParseQualident;

  PROCEDURE ParseIdentDef(VAR p: Parser): SyntaxTree.IdentDefNode;
    VAR name: Names.Name; exportMark: INTEGER; line, column: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    ExpectIdent(p, name);
    IF p.current.kind = Lexer.times THEN
      exportMark := SyntaxTree.exportPublic; Advance(p)
    ELSIF p.current.kind = Lexer.minus THEN
      exportMark := SyntaxTree.exportReadOnly; Advance(p)
    ELSE
      exportMark := SyntaxTree.exportNone
    END;
    RETURN SemanticActions.NewIdentDef(name, exportMark, line, column)
  END ParseIdentDef;

  PROCEDURE ParseIdentList(VAR p: Parser): SyntaxTree.IdentDefNode;
    VAR head, tail, node: SyntaxTree.IdentDefNode;
  BEGIN
    head := ParseIdentDef(p); tail := head;
    WHILE p.current.kind = Lexer.comma DO
      Advance(p);
      node := ParseIdentDef(p);
      tail.next := node; tail := node
    END;
    RETURN head
  END ParseIdentList;

  (* A formal parameter's names are plain identifiers (Oberon2.pdf 10.1:
     FPSection = [VAR] ident {"," ident} ":" Type), not IdentDefs, except
     that poc, as voc, takes "x-" for a read-only parameter (doc/developer/language-
     extensions.md, "Read-only parameters"), kept as the IdentDef's
     exportReadOnly mark, which -strict reports. "x*" is reported and
     skipped, so the rest of the section still parses. *)
  PROCEDURE ParseParamName(VAR p: Parser): SyntaxTree.IdentDefNode;
    VAR name: Names.Name; line, column, mark: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    ExpectIdent(p, name);
    mark := SyntaxTree.exportNone;
    IF p.current.kind = Lexer.minus THEN
      Diagnostics.NotInReport(p.current.line, p.current.column, "a read-only parameter");
      mark := SyntaxTree.exportReadOnly;
      Advance(p)
    ELSIF p.current.kind = Lexer.times THEN
      Diagnostics.Error(p.current.line, p.current.column,
        "a formal parameter cannot have an export mark");
      Advance(p)
    END;
    RETURN SemanticActions.NewIdentDef(name, mark, line, column)
  END ParseParamName;

  PROCEDURE ParseParamNames(VAR p: Parser): SyntaxTree.IdentDefNode;
    VAR head, tail, node: SyntaxTree.IdentDefNode;
  BEGIN
    head := ParseParamName(p); tail := head;
    WHILE p.current.kind = Lexer.comma DO
      Advance(p);
      node := ParseParamName(p);
      tail.next := node; tail := node
    END;
    RETURN head
  END ParseParamNames;

  PROCEDURE ^ ParseExpr(VAR p: Parser): SyntaxTree.ExprNode;
  PROCEDURE ^ ParseType(VAR p: Parser): SyntaxTree.TypeNode;
  PROCEDURE ^ ParseStatementSeq(VAR p: Parser): SyntaxTree.StatementNode;
  PROCEDURE ^ ParseDeclSeq(VAR p: Parser): SyntaxTree.DeclSeqNode;

  (* ---- Designators and expressions ---- *)

  PROCEDURE ParseExprList(VAR p: Parser): SyntaxTree.ExprNode;
    VAR head, tail, node: SyntaxTree.ExprNode;
  BEGIN
    head := ParseExpr(p); tail := head;
    WHILE p.current.kind = Lexer.comma DO
      Advance(p);
      node := ParseExpr(p);
      tail.next := node; tail := node
    END;
    RETURN head
  END ParseExprList;

  (* Speculatively parses a mid-chain type guard "(" Qualident ")" - see
     this module's own header comment, simplification 2. Only ever
     commits (returns TRUE, with sel holding the new GuardSelector) when
     the parenthesized content is exactly a bare, possibly
     module-qualified identifier immediately followed by another
     selector token or by ":=" - the shapes that can never be
     ActualParameters instead. Every other shape rolls the parser all the
     way back to before "(" (a plain record assignment, no pointers mutated in
     between - see Parser's own field comments - so this is an exact,
     cheap restore) and returns FALSE, leaving the "(" for the caller's
     existing ActualParameters/terminal-guard handling. Mirrors
     ParseQualident's own module-qualifier check (IsKnownAlias) rather
     than calling ParseQualident/ExpectIdent/ExpectToken directly, since
     those report diagnostics on a mismatch - an abandoned trial must
     leave no trace. *)
  PROCEDURE TryParseGuardSelector(VAR p: Parser; VAR sel: SyntaxTree.Selector): BOOLEAN;
    VAR saved: Parser; qualifier, name: Names.Name; line, column: INTEGER;
  BEGIN
    saved := p;
    line := p.current.line; column := p.current.column;
    Advance(p); (* past "(" *)
    IF p.current.kind # Lexer.ident THEN p := saved; RETURN FALSE END;
    name := Names.Intern(p.current.lexeme); Advance(p);
    qualifier := NIL;
    IF (p.current.kind = Lexer.period) & IsKnownAlias(p, name) THEN
      Advance(p);
      IF p.current.kind # Lexer.ident THEN p := saved; RETURN FALSE END;
      qualifier := name; name := Names.Intern(p.current.lexeme); Advance(p)
    END;
    IF p.current.kind # Lexer.rightParen THEN p := saved; RETURN FALSE END;
    Advance(p); (* past ")" *)
    IF (p.current.kind # Lexer.period) & (p.current.kind # Lexer.leftBracket)
        & (p.current.kind # Lexer.caret) & (p.current.kind # Lexer.leftParen)
        & (p.current.kind # Lexer.assign) THEN
      p := saved; RETURN FALSE
    END;
    sel := SemanticActions.NewGuardSelector(qualifier, name, line, column);
    RETURN TRUE
  END TryParseGuardSelector;

  PROCEDURE ParseDesignator(VAR p: Parser): SyntaxTree.Designator;
    VAR
      qualifier, name, fieldName: Names.Name;
      d: SyntaxTree.Designator;
      tail, sel: SyntaxTree.Selector;
      indices: SyntaxTree.ExprNode;
      line, column: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    ParseQualident(p, qualifier, name);
    d := SemanticActions.NewDesignator(qualifier, name, line, column);
    tail := NIL;
    LOOP
      line := p.current.line; column := p.current.column;
      IF p.current.kind = Lexer.period THEN
        Advance(p);
        ExpectIdent(p, fieldName);
        sel := SemanticActions.NewFieldSelector(fieldName, line, column)
      ELSIF p.current.kind = Lexer.leftBracket THEN
        Advance(p);
        indices := ParseExprList(p);
        ExpectToken(p, Lexer.rightBracket, "expected ']'");
        sel := SemanticActions.NewIndexSelector(indices, line, column)
      ELSIF p.current.kind = Lexer.caret THEN
        Advance(p);
        sel := SemanticActions.NewDereferenceSelector(line, column)
      ELSIF (p.current.kind = Lexer.leftParen) & TryParseGuardSelector(p, sel) THEN
        (* sel already built by TryParseGuardSelector *)
      ELSE
        EXIT
      END;
      IF tail = NIL THEN d.selectors := sel ELSE tail.next := sel END;
      tail := sel
    END;
    RETURN d
  END ParseDesignator;

  PROCEDURE ParseSet(VAR p: Parser): SyntaxTree.SetExprNode;
    VAR
      head, tail, el: SyntaxTree.SetElementNode;
      low, high: SyntaxTree.ExprNode;
      line, column, elLine, elColumn, depth: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    ExpectToken(p, Lexer.leftBrace, "expected '{'");
    head := NIL; tail := NIL;
    IF p.current.kind # Lexer.rightBrace THEN
      LOOP
        elLine := p.current.line; elColumn := p.current.column;
        low := ParseExpr(p);
        IF p.current.kind = Lexer.assign THEN
          (* "{x := 1}": a record literal without its type's name, which
             only an element of another literal may leave out (Phase 14) *)
          Diagnostics.Error(line, column, "a literal begins with the name of its type, as T{...}");
          depth := 1;
          REPEAT
            IF p.current.kind = Lexer.leftBrace THEN INC(depth)
            ELSIF p.current.kind = Lexer.rightBrace THEN DEC(depth)
            END;
            IF depth > 0 THEN Advance(p) END
          UNTIL (depth = 0) OR (p.current.kind = Lexer.eof);
          EXIT
        END;
        IF p.current.kind = Lexer.upTo THEN
          Advance(p); high := ParseExpr(p)
        ELSE
          high := NIL
        END;
        el := SemanticActions.NewSetElement(low, high, elLine, elColumn);
        IF tail = NIL THEN head := el ELSE tail.next := el END;
        tail := el;
        IF p.current.kind = Lexer.comma THEN Advance(p) ELSE EXIT END
      END
    END;
    ExpectToken(p, Lexer.rightBrace, "expected '}'");
    RETURN SemanticActions.NewSetExpr(head, line, column)
  END ParseSet;

  (* Designator [ActualParameters] (Oberon2.pdf 8.1, 9.2) takes one
     parameter list, so the procedure a function call returns cannot be
     called in the same expression or statement: Pick(0)(3, 4) is an error.
     Said once, at the second "(", and every further parameter list is
     skipped to its matching ")" - otherwise the next token a caller
     expects is missing and a run of unrelated errors follows, the last at
     line 1 (000-todo.org). *)
  PROCEDURE SkipCallOfResult(VAR p: Parser);
    VAR depth: INTEGER;
  BEGIN
    Diagnostics.Error(p.current.line, p.current.column,
      "the result of a call cannot be called directly; assign it to a variable first");
    WHILE p.current.kind = Lexer.leftParen DO
      depth := 0;
      REPEAT
        IF p.current.kind = Lexer.leftParen THEN INC(depth)
        ELSIF p.current.kind = Lexer.rightParen THEN DEC(depth)
        END;
        Advance(p)
      UNTIL (depth = 0) OR (p.current.kind = Lexer.eof)
    END
  END SkipCallOfResult;

  PROCEDURE ^ ParseLiteral(VAR p: Parser; qualifier, name: Names.Name;
                           line, column: INTEGER): SyntaxTree.StructuredLiteralNode;

  PROCEDURE ParseFactor(VAR p: Parser): SyntaxTree.ExprNode;
    VAR
      designator: SyntaxTree.Designator;
      hasParens: BOOLEAN;
      args, inner, operand: SyntaxTree.ExprNode;
      line, column: INTEGER;
      lexeme: SyntaxTree.Ident; string: Lexer.Text;
      literalKind: INTEGER;
      isHex, isLongReal: BOOLEAN;
  BEGIN
    line := p.current.line; column := p.current.column;
    IF p.pendingFactor # NIL THEN
      inner := p.pendingFactor; p.pendingFactor := NIL;
      RETURN inner
    ELSIF p.current.kind = Lexer.ident THEN
      designator := ParseDesignator(p);
      IF p.current.kind = Lexer.leftBrace THEN
        (* Phase 14: "T{...}" *)
        IF designator.selectors # NIL THEN
          Diagnostics.Error(p.current.line, p.current.column,
            "a literal begins with the name of its type, as T{...}")
        END;
        RETURN ParseLiteral(p, designator.qualifier, designator.name, line, column)
      END;
      hasParens := FALSE; args := NIL;
      IF p.current.kind = Lexer.leftParen THEN
        hasParens := TRUE; Advance(p);
        IF p.current.kind # Lexer.rightParen THEN args := ParseExprList(p) END;
        ExpectToken(p, Lexer.rightParen, "expected ')'");
        IF p.current.kind = Lexer.leftParen THEN SkipCallOfResult(p) END
      END;
      RETURN SemanticActions.NewDesignatorExpr(designator, hasParens, args, line, column)
    ELSIF (p.current.kind = Lexer.integer) OR (p.current.kind = Lexer.real)
        OR (p.current.kind = Lexer.charConst) OR (p.current.kind = Lexer.string) THEN
      literalKind := p.current.kind;
      COPY(p.current.lexeme, lexeme); string := p.current.text;
      isHex := p.current.isHex; isLongReal := p.current.isLongReal;
      Advance(p);
      RETURN SemanticActions.NewLiteralExpr(literalKind, lexeme, string, isHex, isLongReal, line, column)
    ELSIF p.current.kind = Lexer.nilKeyword THEN
      Advance(p);
      RETURN SemanticActions.NewNilExpr(line, column)
    ELSIF p.current.kind = Lexer.leftBrace THEN
      RETURN ParseSet(p)
    ELSIF p.current.kind = Lexer.leftParen THEN
      Advance(p);
      inner := ParseExpr(p);
      ExpectToken(p, Lexer.rightParen, "expected ')'");
      RETURN inner
    ELSIF p.current.kind = Lexer.tilde THEN
      Advance(p);
      operand := ParseFactor(p);
      RETURN SemanticActions.NewUnaryExpr(Lexer.tilde, operand, line, column)
    ELSE
      Report(p, "expected an expression");
      RETURN SemanticActions.NewNilExpr(line, column)
    END
  END ParseFactor;

  PROCEDURE ParseTerm(VAR p: Parser): SyntaxTree.ExprNode;
    VAR left, right: SyntaxTree.ExprNode; op, line, column: INTEGER;
  BEGIN
    left := ParseFactor(p);
    WHILE IsMulOp(p.current.kind) DO
      op := p.current.kind; line := p.current.line; column := p.current.column;
      Advance(p);
      right := ParseFactor(p);
      left := SemanticActions.NewBinaryExpr(op, left, right, line, column)
    END;
    RETURN left
  END ParseTerm;

  PROCEDURE ParseSimpleExpr(VAR p: Parser): SyntaxTree.ExprNode;
    VAR result, right: SyntaxTree.ExprNode; sign, op, line, column: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    sign := 0;
    IF (p.pendingFactor = NIL) & ((p.current.kind = Lexer.plus) OR (p.current.kind = Lexer.minus)) THEN
      sign := p.current.kind; Advance(p)
    END;
    result := ParseTerm(p);
    IF sign = Lexer.minus THEN
      result := SemanticActions.NewUnaryExpr(Lexer.minus, result, line, column)
    END;
    WHILE IsAddOp(p.current.kind) DO
      op := p.current.kind; line := p.current.line; column := p.current.column;
      Advance(p);
      right := ParseTerm(p);
      result := SemanticActions.NewBinaryExpr(op, result, right, line, column)
    END;
    RETURN result
  END ParseSimpleExpr;

  PROCEDURE ParseExpr(VAR p: Parser): SyntaxTree.ExprNode;
    VAR left, right: SyntaxTree.ExprNode; op, line, column: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    left := ParseSimpleExpr(p);
    IF IsRelation(p.current.kind) THEN
      op := p.current.kind; Advance(p);
      right := ParseSimpleExpr(p);
      left := SemanticActions.NewBinaryExpr(op, left, right, line, column)
    END;
    RETURN left
  END ParseExpr;

  PROCEDURE ^ ParseCaseLabel(VAR p: Parser): SyntaxTree.CaseLabelNode;

  (* Phase 14 (doc/developer/language-extensions.md, "Record and array literals"):
     the elements of a literal, from its "{" to its "}". Each is "field :=
     expression", "[labels]: expression" (the labels as a CASE's), or an
     expression, and in a nested "{...}" that may be a set constructor,
     "expression .. expression". An element that begins
     with "{" is a literal without its type's name when "," or "}" follows
     it, resolved by the checker from the element's type; when anything
     else follows ("{1} + s"), it can only be a set constructor, and the
     expression goes on from it (pendingFactor). *)
  PROCEDURE ParseLiteralElements(VAR p: Parser): SyntaxTree.LiteralElementNode;
    VAR
      head, tail, el: SyntaxTree.LiteralElementNode;
      field, empty: Names.Name;
      value, high: SyntaxTree.ExprNode;
      nested: SyntaxTree.StructuredLiteralNode;
      indexes, lastIndex, label: SyntaxTree.CaseLabelNode;
      saved: Parser;
      line, column: INTEGER;
  BEGIN
    ExpectToken(p, Lexer.leftBrace, "expected '{'");
    head := NIL; tail := NIL; empty := NIL;
    IF p.current.kind # Lexer.rightBrace THEN
      LOOP
        line := p.current.line; column := p.current.column;
        field := NIL; high := NIL; indexes := NIL;
        IF p.current.kind = Lexer.leftBracket THEN
          Advance(p);
          indexes := ParseCaseLabel(p); lastIndex := indexes;
          WHILE p.current.kind = Lexer.comma DO
            Advance(p);
            label := ParseCaseLabel(p);
            lastIndex.next := label; lastIndex := label
          END;
          ExpectToken(p, Lexer.rightBracket, "expected ']'");
          ExpectToken(p, Lexer.colon, "expected ':'")
        ELSIF p.current.kind = Lexer.ident THEN
          saved := p; field := Names.Intern(p.current.lexeme); Advance(p);
          IF p.current.kind = Lexer.assign THEN Advance(p) ELSE p := saved; field := NIL END
        END;
        IF p.current.kind = Lexer.leftBrace THEN
          nested := ParseLiteral(p, empty, empty, p.current.line, p.current.column);
          IF (p.current.kind = Lexer.comma) OR (p.current.kind = Lexer.rightBrace) THEN
            value := nested
          ELSE
            p.pendingFactor := SemanticActions.SetFromLiteral(nested);
            value := ParseExpr(p)
          END
        ELSE
          value := ParseExpr(p)
        END;
        IF p.current.kind = Lexer.upTo THEN Advance(p); high := ParseExpr(p) END;
        el := SemanticActions.NewLiteralElement(field, value, high, line, column);
        el.indexes := indexes;
        IF tail = NIL THEN head := el ELSE tail.next := el END;
        tail := el;
        IF p.current.kind = Lexer.comma THEN Advance(p) ELSE EXIT END
      END
    END;
    ExpectToken(p, Lexer.rightBrace, "expected '}'");
    RETURN head
  END ParseLiteralElements;

  PROCEDURE ParseLiteral(VAR p: Parser; qualifier, name: Names.Name;
                         line, column: INTEGER): SyntaxTree.StructuredLiteralNode;
    VAR lit: SyntaxTree.StructuredLiteralNode;
  BEGIN
    lit := SemanticActions.NewStructuredLiteral(qualifier, name, ParseLiteralElements(p), line, column);
    lit.fromInterface := p.interfaceText;
    RETURN lit
  END ParseLiteral;

  (* ---- Types ---- *)

  PROCEDURE ^ ParseFieldInitializers(VAR p: Parser; fields: SyntaxTree.FieldListNode);

  PROCEDURE ParseFieldList(VAR p: Parser): SyntaxTree.FieldListNode;
    VAR
      names: SyntaxTree.IdentDefNode;
      type: SyntaxTree.TypeNode;
      line, column: INTEGER;
      fields: SyntaxTree.FieldListNode;
  BEGIN
    line := p.current.line; column := p.current.column;
    IF p.current.kind = Lexer.ident THEN
      names := ParseIdentList(p);
      ExpectToken(p, Lexer.colon, "expected ':'");
      type := ParseType(p)
    ELSE
      names := NIL; type := NIL
    END;
    fields := SemanticActions.NewFieldList(names, type, line, column);
    IF (names # NIL) & (p.current.kind = Lexer.assign) THEN ParseFieldInitializers(p, fields) END;
    RETURN fields
  END ParseFieldList;

  PROCEDURE ParseFPSection(VAR p: Parser): SyntaxTree.FPSectionNode;
    VAR
      isVar: BOOLEAN;
      names, name: SyntaxTree.IdentDefNode;
      type: SyntaxTree.TypeNode;
      line, column: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    isVar := FALSE;
    IF p.current.kind = Lexer.varKeyword THEN isVar := TRUE; Advance(p) END;
    names := ParseParamNames(p);
    IF isVar THEN
      name := names;
      WHILE name # NIL DO
        IF name.exportMark = SyntaxTree.exportReadOnly THEN
          Diagnostics.Error(name.line, name.column, "a VAR parameter cannot be read-only")
        END;
        name := name.next
      END
    END;
    ExpectToken(p, Lexer.colon, "expected ':'");
    type := ParseType(p);
    RETURN SemanticActions.NewFPSection(isVar, names, type, line, column)
  END ParseFPSection;

  PROCEDURE ParseFormalPars(VAR p: Parser): SyntaxTree.FormalParsNode;
    VAR
      head, tail, section: SyntaxTree.FPSectionNode;
      returnType: SyntaxTree.QualidentTypeNode;
      qualifier, name: Names.Name;
      line, column, rtLine, rtColumn: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    ExpectToken(p, Lexer.leftParen, "expected '('");
    head := NIL; tail := NIL;
    IF p.current.kind # Lexer.rightParen THEN
      head := ParseFPSection(p); tail := head;
      WHILE p.current.kind = Lexer.semicolon DO
        Advance(p);
        section := ParseFPSection(p);
        tail.next := section; tail := section
      END
    END;
    ExpectToken(p, Lexer.rightParen, "expected ')'");
    returnType := NIL;
    IF p.current.kind = Lexer.colon THEN
      rtLine := p.current.line; rtColumn := p.current.column;
      Advance(p);
      ParseQualident(p, qualifier, name);
      returnType := SemanticActions.NewQualidentType(qualifier, name, rtLine, rtColumn)
    END;
    RETURN SemanticActions.NewFormalPars(head, returnType, line, column)
  END ParseFormalPars;

  PROCEDURE ParseType(VAR p: Parser): SyntaxTree.TypeNode;
    VAR
      qualifier, name: Names.Name;
      line, column: INTEGER;
      lengths, len: SyntaxTree.ExprNode;
      lenTail: SyntaxTree.ExprNode;
      elementType, base: SyntaxTree.TypeNode;
      baseType: SyntaxTree.QualidentTypeNode;
      head, tail, field: SyntaxTree.FieldListNode;
      record: SyntaxTree.RecordTypeNode;
      formals: SyntaxTree.FormalParsNode;
  BEGIN
    line := p.current.line; column := p.current.column;
    IF p.current.kind = Lexer.ident THEN
      ParseQualident(p, qualifier, name);
      RETURN SemanticActions.NewQualidentType(qualifier, name, line, column)
    ELSIF p.current.kind = Lexer.arrayKeyword THEN
      Advance(p);
      lengths := NIL; lenTail := NIL;
      IF p.current.kind # Lexer.ofKeyword THEN
        len := ParseExpr(p); lengths := len; lenTail := len;
        WHILE p.current.kind = Lexer.comma DO
          Advance(p);
          len := ParseExpr(p);
          lenTail.next := len; lenTail := len
        END
      END;
      ExpectToken(p, Lexer.ofKeyword, "expected 'OF'");
      elementType := ParseType(p);
      RETURN SemanticActions.NewArrayType(lengths, elementType, line, column)
    ELSIF p.current.kind = Lexer.recordKeyword THEN
      Advance(p);
      baseType := NIL;
      IF p.current.kind = Lexer.leftParen THEN
        Advance(p);
        ParseQualident(p, qualifier, name);
        baseType := SemanticActions.NewQualidentType(qualifier, name, line, column);
        ExpectToken(p, Lexer.rightParen, "expected ')'")
      END;
      head := ParseFieldList(p); tail := head;
      WHILE p.current.kind = Lexer.semicolon DO
        Advance(p);
        field := ParseFieldList(p);
        tail.next := field; tail := field
      END;
      record := SemanticActions.NewRecordType(baseType, head, line, column);
      IF p.current.kind = Lexer.endKeyword THEN
        record.endLine := p.current.line; record.endColumn := p.current.column
      END;
      ExpectToken(p, Lexer.endKeyword, "expected 'END'");
      RETURN record
    ELSIF p.current.kind = Lexer.pointerKeyword THEN
      Advance(p);
      ExpectToken(p, Lexer.toKeyword, "expected 'TO'");
      base := ParseType(p);
      RETURN SemanticActions.NewPointerType(base, line, column)
    ELSIF p.current.kind = Lexer.procedureKeyword THEN
      Advance(p);
      formals := NIL;
      IF p.current.kind = Lexer.leftParen THEN formals := ParseFormalPars(p) END;
      RETURN SemanticActions.NewProcedureType(formals, line, column)
    ELSE
      Report(p, "expected a type");
      RETURN SemanticActions.NewQualidentType(NIL, Names.missing, line, column)
    END
  END ParseType;

  (* ---- Receiver ---- *)

  PROCEDURE ParseReceiver(VAR p: Parser): SyntaxTree.ReceiverNode;
    VAR isVar: BOOLEAN; name, typeName: Names.Name; line, column: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    ExpectToken(p, Lexer.leftParen, "expected '('");
    isVar := FALSE;
    IF p.current.kind = Lexer.varKeyword THEN isVar := TRUE; Advance(p) END;
    ExpectIdent(p, name);
    ExpectToken(p, Lexer.colon, "expected ':'");
    ExpectIdent(p, typeName);
    ExpectToken(p, Lexer.rightParen, "expected ')'");
    RETURN SemanticActions.NewReceiver(isVar, name, typeName, line, column)
  END ParseReceiver;

  (* ---- Statements ---- *)

  PROCEDURE ParseCaseLabel(VAR p: Parser): SyntaxTree.CaseLabelNode;
    VAR low, high: SyntaxTree.ExprNode; line, column: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    low := ParseExpr(p);
    high := NIL;
    IF p.current.kind = Lexer.upTo THEN Advance(p); high := ParseExpr(p) END;
    RETURN SemanticActions.NewCaseLabel(low, high, line, column)
  END ParseCaseLabel;

  PROCEDURE ParseCase(VAR p: Parser): SyntaxTree.CaseNode;
    VAR
      head, tail, label: SyntaxTree.CaseLabelNode;
      body: SyntaxTree.StatementNode;
      line, column: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    IF (p.current.kind = Lexer.verticalBar) OR (p.current.kind = Lexer.elseKeyword)
        OR (p.current.kind = Lexer.endKeyword) THEN
      RETURN NIL (* an empty case arm *)
    END;
    head := ParseCaseLabel(p); tail := head;
    WHILE p.current.kind = Lexer.comma DO
      Advance(p);
      label := ParseCaseLabel(p);
      tail.next := label; tail := label
    END;
    ExpectToken(p, Lexer.colon, "expected ':'");
    body := ParseStatementSeq(p);
    RETURN SemanticActions.NewCase(head, body, line, column)
  END ParseCase;

  PROCEDURE ParseGuard(VAR p: Parser; VAR variableQualifier, variableName,
                        typeQualifier, typeName: Names.Name);
  BEGIN
    ParseQualident(p, variableQualifier, variableName);
    ExpectToken(p, Lexer.colon, "expected ':'");
    ParseQualident(p, typeQualifier, typeName)
  END ParseGuard;

  PROCEDURE ParseStatement(VAR p: Parser): SyntaxTree.StatementNode;
    VAR
      line, column, branchLine, branchColumn: INTEGER;
      designator: SyntaxTree.Designator;
      expr, value: SyntaxTree.ExprNode;
      hasParens: BOOLEAN;
      args: SyntaxTree.ExprNode;
      branches, branchTail, branch: SyntaxTree.IfBranchNode;
      elseBody, body: SyntaxTree.StatementNode;
      hasElse: BOOLEAN;
      cases, caseTail, caseNode: SyntaxTree.CaseNode;
      variable: Names.Name;
      start, stop, step: SyntaxTree.ExprNode;
      guards, guardTail, guard: SyntaxTree.WithGuardNode;
      variableQualifier, variableName, typeQualifier, typeName: Names.Name;
  BEGIN
    line := p.current.line; column := p.current.column;
    IF p.current.kind = Lexer.ident THEN
      designator := ParseDesignator(p);
      IF p.current.kind = Lexer.assign THEN
        Advance(p);
        value := ParseExpr(p);
        RETURN SemanticActions.NewAssignStatement(designator, value, line, column)
      ELSE
        hasParens := FALSE; args := NIL;
        IF p.current.kind = Lexer.leftParen THEN
          hasParens := TRUE; Advance(p);
          IF p.current.kind # Lexer.rightParen THEN args := ParseExprList(p) END;
          ExpectToken(p, Lexer.rightParen, "expected ')'");
          IF p.current.kind = Lexer.leftParen THEN SkipCallOfResult(p) END
        END;
        RETURN SemanticActions.NewCallStatement(designator, hasParens, args, line, column)
      END
    ELSIF p.current.kind = Lexer.ifKeyword THEN
      Advance(p);
      expr := ParseExpr(p);
      ExpectToken(p, Lexer.thenKeyword, "expected 'THEN'");
      body := ParseStatementSeq(p);
      branches := SemanticActions.NewIfBranch(expr, body, line, column);
      branchTail := branches;
      WHILE p.current.kind = Lexer.elsifKeyword DO
        branchLine := p.current.line; branchColumn := p.current.column;
        Advance(p);
        expr := ParseExpr(p);
        ExpectToken(p, Lexer.thenKeyword, "expected 'THEN'");
        body := ParseStatementSeq(p);
        branch := SemanticActions.NewIfBranch(expr, body, branchLine, branchColumn);
        branchTail.next := branch; branchTail := branch
      END;
      elseBody := NIL;
      IF p.current.kind = Lexer.elseKeyword THEN
        Advance(p); elseBody := ParseStatementSeq(p)
      END;
      ExpectToken(p, Lexer.endKeyword, "expected 'END'");
      RETURN SemanticActions.NewIfStatement(branches, elseBody, line, column)
    ELSIF p.current.kind = Lexer.caseKeyword THEN
      Advance(p);
      expr := ParseExpr(p);
      ExpectToken(p, Lexer.ofKeyword, "expected 'OF'");
      cases := ParseCase(p); caseTail := cases;
      WHILE p.current.kind = Lexer.verticalBar DO
        Advance(p);
        caseNode := ParseCase(p);
        IF caseTail = NIL THEN cases := caseNode ELSE caseTail.next := caseNode END;
        IF caseNode # NIL THEN caseTail := caseNode END
      END;
      elseBody := NIL; hasElse := FALSE;
      IF p.current.kind = Lexer.elseKeyword THEN
        Advance(p); elseBody := ParseStatementSeq(p); hasElse := TRUE
      END;
      ExpectToken(p, Lexer.endKeyword, "expected 'END'");
      RETURN SemanticActions.NewCaseStatement(expr, cases, elseBody, hasElse, line, column)
    ELSIF p.current.kind = Lexer.whileKeyword THEN
      Advance(p);
      expr := ParseExpr(p);
      ExpectToken(p, Lexer.doKeyword, "expected 'DO'");
      body := ParseStatementSeq(p);
      ExpectToken(p, Lexer.endKeyword, "expected 'END'");
      RETURN SemanticActions.NewWhileStatement(expr, body, line, column)
    ELSIF p.current.kind = Lexer.repeatKeyword THEN
      Advance(p);
      body := ParseStatementSeq(p);
      ExpectToken(p, Lexer.untilKeyword, "expected 'UNTIL'");
      expr := ParseExpr(p);
      RETURN SemanticActions.NewRepeatStatement(body, expr, line, column)
    ELSIF p.current.kind = Lexer.forKeyword THEN
      Advance(p);
      ExpectIdent(p, variable);
      ExpectToken(p, Lexer.assign, "expected ':='");
      start := ParseExpr(p);
      ExpectToken(p, Lexer.toKeyword, "expected 'TO'");
      stop := ParseExpr(p);
      step := NIL;
      IF p.current.kind = Lexer.byKeyword THEN Advance(p); step := ParseExpr(p) END;
      ExpectToken(p, Lexer.doKeyword, "expected 'DO'");
      body := ParseStatementSeq(p);
      ExpectToken(p, Lexer.endKeyword, "expected 'END'");
      RETURN SemanticActions.NewForStatement(variable, start, stop, step, body, line, column)
    ELSIF p.current.kind = Lexer.loopKeyword THEN
      Advance(p);
      body := ParseStatementSeq(p);
      ExpectToken(p, Lexer.endKeyword, "expected 'END'");
      RETURN SemanticActions.NewLoopStatement(body, line, column)
    ELSIF p.current.kind = Lexer.withKeyword THEN
      Advance(p);
      ParseGuard(p, variableQualifier, variableName, typeQualifier, typeName);
      ExpectToken(p, Lexer.doKeyword, "expected 'DO'");
      body := ParseStatementSeq(p);
      guards := SemanticActions.NewWithGuard(variableQualifier, variableName,
                                              typeQualifier, typeName, body, line, column);
      guardTail := guards;
      WHILE p.current.kind = Lexer.verticalBar DO
        (* the guard's own position; the WITH keeps the WITH's *)
        branchLine := p.current.line; branchColumn := p.current.column;
        Advance(p);
        ParseGuard(p, variableQualifier, variableName, typeQualifier, typeName);
        ExpectToken(p, Lexer.doKeyword, "expected 'DO'");
        body := ParseStatementSeq(p);
        guard := SemanticActions.NewWithGuard(variableQualifier, variableName,
                                               typeQualifier, typeName, body, branchLine, branchColumn);
        guardTail.next := guard; guardTail := guard
      END;
      elseBody := NIL; hasElse := FALSE;
      IF p.current.kind = Lexer.elseKeyword THEN
        Advance(p); elseBody := ParseStatementSeq(p); hasElse := TRUE
      END;
      ExpectToken(p, Lexer.endKeyword, "expected 'END'");
      RETURN SemanticActions.NewWithStatement(guards, elseBody, hasElse, line, column)
    ELSIF p.current.kind = Lexer.exitKeyword THEN
      Advance(p);
      RETURN SemanticActions.NewExitStatement(line, column)
    ELSIF p.current.kind = Lexer.returnKeyword THEN
      Advance(p);
      value := NIL;
      IF (p.current.kind # Lexer.semicolon) & (p.current.kind # Lexer.endKeyword)
          & (p.current.kind # Lexer.elseKeyword) & (p.current.kind # Lexer.elsifKeyword)
          & (p.current.kind # Lexer.untilKeyword) & (p.current.kind # Lexer.verticalBar)
          & (p.current.kind # Lexer.eof) THEN
        value := ParseExpr(p)
      END;
      RETURN SemanticActions.NewReturnStatement(value, line, column)
    ELSE
      RETURN NIL (* an empty statement *)
    END
  END ParseStatement;

  (* TRUE when kind begins a statement that ends with END *)
  PROCEDURE EndsWithEnd(kind: INTEGER): BOOLEAN;
  BEGIN
    RETURN (kind = Lexer.ifKeyword) OR (kind = Lexer.caseKeyword)
      OR (kind = Lexer.whileKeyword) OR (kind = Lexer.forKeyword)
      OR (kind = Lexer.loopKeyword) OR (kind = Lexer.withKeyword)
  END EndsWithEnd;

  (* The current token is a name and the next is ";", "." or the end of
     the text: what ends a procedure or a module, "END P;" *)
  PROCEDURE AtBlockEndName(VAR p: Parser): BOOLEAN;
    VAR saved: Parser; kind: INTEGER;
  BEGIN
    IF p.current.kind # Lexer.ident THEN RETURN FALSE END;
    saved := p; Skip(p); kind := p.current.kind; p := saved;
    RETURN (kind = Lexer.semicolon) OR (kind = Lexer.period) OR (kind = Lexer.eof)
  END AtBlockEndName;

  (* A statement that does not end in ";" or a stop token (IsStop) is
     taken to be followed by a missing ";" when a statement can begin
     there; otherwise what follows it is skipped up to one of them. But a
     statement that ends with END followed by "P;" or "M." took the END
     of the procedure or module around it: its own END is missing, and the
     sequence ends there, so that the block's END is the one read. *)
  PROCEDURE ParseStatementSeq(VAR p: Parser): SyntaxTree.StatementNode;
    VAR head, tail, node: SyntaxTree.StatementNode; endsWithEnd: BOOLEAN;
  BEGIN
    endsWithEnd := EndsWithEnd(p.current.kind);
    head := ParseStatement(p); tail := head;
    LOOP
      WHILE (p.current.kind # Lexer.semicolon) & ~IsStop(p.current.kind)
          & ~BeginsStatement(p.current.kind) DO
        Report(p, "expected ';'"); SkipTo(p, TRUE)
      END;
      IF p.current.kind = Lexer.semicolon THEN
        Advance(p)
      ELSIF IsStop(p.current.kind) THEN
        EXIT
      ELSIF endsWithEnd & AtBlockEndName(p) THEN
        Report(p, "expected 'END'"); EXIT
      ELSE
        Report(p, "expected ';'")
      END;
      endsWithEnd := EndsWithEnd(p.current.kind);
      node := ParseStatement(p);
      IF node # NIL THEN
        IF tail = NIL THEN head := node ELSE tail.next := node END;
        tail := node
      END
    END;
    RETURN head
  END ParseStatementSeq;

  (* ---- Declarations ---- *)

  PROCEDURE ParseConstDecl(VAR p: Parser): SyntaxTree.ConstDeclNode;
    VAR name: SyntaxTree.IdentDefNode; value: SyntaxTree.ExprNode; line, column: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    name := ParseIdentDef(p);
    ExpectToken(p, Lexer.equal, "expected '='");
    value := ParseExpr(p);
    RETURN SemanticActions.NewConstDecl(name, value, line, column)
  END ParseConstDecl;

  PROCEDURE ParseTypeDecl(VAR p: Parser): SyntaxTree.TypeDeclNode;
    VAR name: SyntaxTree.IdentDefNode; type: SyntaxTree.TypeNode; line, column: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    name := ParseIdentDef(p);
    ExpectToken(p, Lexer.equal, "expected '='");
    type := ParseType(p);
    RETURN SemanticActions.NewTypeDecl(name, type, line, column)
  END ParseTypeDecl;

  (* Phase 11 A23, poc's extension (doc/developer/language-extensions.md, "Variable
     initializers"): "VAR x, y: T := e" gives each name the assignment
     "name := e", evaluated once for each of them - so the expression is
     parsed once per name, going back over its tokens each time, and every
     assignment has its own copy (a function call in it is made once per
     variable). If the first parse met an error the copies are not made, so
     the error is reported once. *)
  PROCEDURE ParseInitializers(VAR p: Parser; decl: SyntaxTree.VarDeclNode);
    VAR
      start: Parser; name: SyntaxTree.IdentDefNode; value: SyntaxTree.ExprNode;
      assignment: SyntaxTree.AssignStatementNode; tail: SyntaxTree.StatementNode;
      errorsBefore, line, column: INTEGER; empty: Names.Name;
  BEGIN
    line := p.current.line; column := p.current.column; (* the := *)
    Diagnostics.NotInReport(line, column, "a variable initializer");
    Advance(p);
    start := p; errorsBefore := Diagnostics.errorCount;
    empty := NIL; tail := NIL; name := decl.names;
    WHILE name # NIL DO
      IF name # decl.names THEN p := start END;
      value := ParseExpr(p);
      (* at the value's position, so an error in it, the same for every
         name of the list, is reported once (Diagnostics.Error) *)
      assignment := SemanticActions.NewAssignStatement(
        SemanticActions.NewDesignator(empty, name.name, name.line, name.column),
        value, line, column);
      assignment.initializerLine := line; assignment.initializerColumn := column;
      IF tail = NIL THEN decl.initializers := assignment ELSE tail.next := assignment END;
      tail := assignment;
      IF Diagnostics.errorCount # errorsBefore THEN name := NIL ELSE name := name.next END
    END
  END ParseInitializers;

  (* Phase 11 D17: ":= e" after a record field list's type, the default
     of every field of the list. As for a variable (ParseInitializers), e is
     parsed once for each name, so each field has its own copy, evaluated
     for it alone. In a .sym file the initializer is "..", which says only
     that there is one: its value stays in the module that declared it. *)
  PROCEDURE ParseFieldInitializers(VAR p: Parser; fields: SyntaxTree.FieldListNode);
    VAR
      start: Parser; name: SyntaxTree.IdentDefNode; value, tail: SyntaxTree.ExprNode;
      errorsBefore: INTEGER;
  BEGIN
    fields.initializerLine := p.current.line; fields.initializerColumn := p.current.column;
    Advance(p);
    IF p.interfaceText & (p.current.kind = Lexer.upTo) THEN Advance(p); RETURN END;
    Diagnostics.NotInReport(fields.initializerLine, fields.initializerColumn, "a record field initializer");
    start := p; errorsBefore := Diagnostics.errorCount;
    tail := NIL; name := fields.names;
    WHILE name # NIL DO
      IF name # fields.names THEN p := start END;
      value := ParseExpr(p);
      IF tail = NIL THEN fields.initializers := value ELSE tail.next := value END;
      tail := value;
      IF Diagnostics.errorCount # errorsBefore THEN name := NIL ELSE name := name.next END
    END
  END ParseFieldInitializers;

  PROCEDURE ^ ParseExternalAttribute(VAR p: Parser; VAR convention, name: Names.Name);

  (* "[conv [, name]] x, y: T" is an external variable's declaration
     (doc/developer/language-extensions.md, "External variables"), the
     attribute an external procedure takes (ParseExternalAttribute); what
     it may be is SemanticActions.ResolveOneVarDecl's to check, except that
     it has no initializer, the storage not being the module's *)
  PROCEDURE ParseVarDecl(VAR p: Parser): SyntaxTree.VarDeclNode;
    VAR
      names: SyntaxTree.IdentDefNode; type: SyntaxTree.TypeNode; line, column: INTEGER;
      decl: SyntaxTree.VarDeclNode; convention, externalName: Names.Name;
  BEGIN
    line := p.current.line; column := p.current.column;
    convention := NIL; externalName := NIL;
    IF p.current.kind = Lexer.leftBracket THEN ParseExternalAttribute(p, convention, externalName) END;
    names := ParseIdentList(p);
    ExpectToken(p, Lexer.colon, "expected ':'");
    type := ParseType(p);
    decl := SemanticActions.NewVarDecl(names, type, line, column);
    decl.externalConvention := convention; decl.externalName := externalName;
    IF p.current.kind = Lexer.assign THEN
      IF convention # NIL THEN
        Diagnostics.Error(p.current.line, p.current.column, "an external variable cannot have an initializer")
      END;
      ParseInitializers(p, decl)
    END;
    RETURN decl
  END ParseVarDecl;

  (* statements with the initializers of declarations' variables in front,
     in the order they were declared (Phase 11 A23) *)
  PROCEDURE WithInitializers(declarations: SyntaxTree.DeclSeqNode;
                             statements: SyntaxTree.StatementNode): SyntaxTree.StatementNode;
    VAR decl: SyntaxTree.VarDeclNode; head, tail, s: SyntaxTree.StatementNode;
  BEGIN
    head := NIL; tail := NIL;
    IF declarations # NIL THEN
      decl := declarations.varDecls;
      WHILE decl # NIL DO
        s := decl.initializers;
        WHILE s # NIL DO
          IF tail = NIL THEN head := s ELSE tail.next := s END;
          tail := s; s := s.next
        END;
        decl := decl.next
      END
    END;
    IF tail = NIL THEN RETURN statements END;
    tail.next := statements;
    RETURN head
  END WithInitializers;

  (* "[" string [ "," string ] "]" right after PROCEDURE - the already-
     decided external-procedure-declaration syntax (AGENTS.md, "External
     procedures"; PLAN.md's "Open design questions"). Lexer.ScanString
     strips the surrounding quotes itself, so p.current.lexeme is already
     the bare convention/name text. *)
  PROCEDURE ParseExternalAttribute(VAR p: Parser; VAR convention, name: Names.Name);

    (* the current string token, in an identifier's room: a longer string
       has only its start in the lexeme (Lexer, header), so it is an error,
       not a silently shorter name *)
    PROCEDURE TakeName(VAR p: Parser; VAR result: Names.Name);
    BEGIN
      IF LEN(p.current.text^) > LEN(p.current.lexeme) THEN
        Diagnostics.Error(p.current.line, p.current.column, "name too long")
      END;
      result := Names.Intern(p.current.lexeme); Advance(p)
    END TakeName;

  BEGIN
    ExpectToken(p, Lexer.leftBracket, "expected '['");
    IF p.current.kind = Lexer.string THEN
      TakeName(p, convention)
    ELSE
      Diagnostics.Error(p.current.line, p.current.column, "expected a calling-convention string");
      convention := NIL
    END;
    name := NIL;
    IF p.current.kind = Lexer.comma THEN
      Advance(p);
      IF p.current.kind = Lexer.string THEN
        TakeName(p, name)
      ELSE
        Diagnostics.Error(p.current.line, p.current.column, "expected an external-name string")
      END
    END;
    ExpectToken(p, Lexer.rightBracket, "expected ']'")
  END ParseExternalAttribute;

  PROCEDURE ParseProcDecl(VAR p: Parser; isForward, isExternal: BOOLEAN;
                          externalConvention, externalName: Names.Name;
                          line, column: INTEGER): SyntaxTree.ProcDeclNode;
    VAR
      receiver: SyntaxTree.ReceiverNode;
      name: SyntaxTree.IdentDefNode;
      formals: SyntaxTree.FormalParsNode;
      declarations: SyntaxTree.DeclSeqNode;
      statements: SyntaxTree.StatementNode;
      endName: Names.Name;
      endLine, endColumn: INTEGER;
      node: SyntaxTree.ProcDeclNode;
  BEGIN
    receiver := NIL; endLine := 0; endColumn := 0;
    (* An external procedure is never type-bound (AGENTS.md); a receiver
       written on one is left to misparse its "(" as FormalPars rather
       than specially accommodated - see PLAN.md's own note on this. *)
    IF ~isExternal & (p.current.kind = Lexer.leftParen) THEN receiver := ParseReceiver(p) END;
    name := ParseIdentDef(p);
    formals := NIL;
    IF p.current.kind = Lexer.leftParen THEN formals := ParseFormalPars(p) END;
    declarations := NIL; statements := NIL; endName := NIL;
    IF ~isForward & ~isExternal THEN
      ExpectToken(p, Lexer.semicolon, "expected ';'");
      declarations := ParseDeclSeq(p);
      IF p.current.kind = Lexer.beginKeyword THEN
        Advance(p); statements := ParseStatementSeq(p)
      END;
      statements := WithInitializers(declarations, statements);
      endLine := p.current.line; endColumn := p.current.column;
      ExpectToken(p, Lexer.endKeyword, "expected 'END'");
      ExpectIdent(p, endName);
      IF name.name # endName THEN
        ReportEndName(line, column, "procedure END identifier does not match its name", endName, name.name)
      END
    END;
    node := SemanticActions.NewProcDecl(isForward, isExternal, externalConvention, externalName,
                                        receiver, name, formals,
                                        declarations, statements, endName, line, column);
    node.endLine := endLine; node.endColumn := endColumn;
    RETURN node
  END ParseProcDecl;

  (* One ProcedureDeclaration or ForwardDeclaration and its ";", appended
     to head/tail; p.current is its PROCEDURE keyword. *)
  PROCEDURE ParseProcedureInDeclSeq(VAR p: Parser; VAR head, tail: SyntaxTree.ProcDeclNode);
    VAR
      procNode: SyntaxTree.ProcDeclNode; line, column: INTEGER;
      isForward, isExternal: BOOLEAN;
      externalConvention, externalName: Names.Name;
  BEGIN
    line := p.current.line; column := p.current.column;
    Advance(p);
    isForward := FALSE; isExternal := FALSE;
    externalConvention := NIL; externalName := NIL;
    IF p.current.kind = Lexer.caret THEN
      isForward := TRUE; Advance(p)
    ELSIF p.current.kind = Lexer.leftBracket THEN
      isExternal := TRUE;
      ParseExternalAttribute(p, externalConvention, externalName)
    END;
    procNode := ParseProcDecl(p, isForward, isExternal, externalConvention, externalName,
                               line, column);
    ExpectToken(p, Lexer.semicolon, "expected ';'");
    IF tail = NIL THEN head := procNode ELSE tail.next := procNode END;
    tail := procNode
  END ParseProcedureInDeclSeq;

  (* After a declaration that does not end in ";", or text that is not a
     declaration, the parser skips to the next ";" or stop token (IsStop)
     and goes on in the same CONST, TYPE or VAR section. The sequence ends
     at BEGIN, END or the end of the text. *)
  PROCEDURE ParseDeclSeq(VAR p: Parser): SyntaxTree.DeclSeqNode;
    VAR
      constHead, constTail, constNode: SyntaxTree.ConstDeclNode;
      typeHead, typeTail, typeNode: SyntaxTree.TypeDeclNode;
      varHead, varTail, varNode: SyntaxTree.VarDeclNode;
      procHead, procTail: SyntaxTree.ProcDeclNode;
      line, column, section: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    constHead := NIL; constTail := NIL;
    typeHead := NIL; typeTail := NIL;
    varHead := NIL; varTail := NIL;
    procHead := NIL; procTail := NIL;
    section := Lexer.eof; (* the keyword of the section the parser is in, if any *)
    (* Oberon2.pdf 10 puts every CONST/TYPE/VAR section before the first
       procedure; poc also lets them follow procedures (doc/developer/language-
       extensions.md, "Declarations after procedures"), which -strict
       reports at the section's keyword *)
    LOOP
      IF (p.current.kind = Lexer.constKeyword) OR (p.current.kind = Lexer.typeKeyword)
          OR (p.current.kind = Lexer.varKeyword) THEN
        IF procHead # NIL THEN
          Diagnostics.NotInReport(p.current.line, p.current.column,
            "a CONST, TYPE or VAR section after a procedure")
        END;
        section := p.current.kind;
        Advance(p)
      ELSIF (section = Lexer.constKeyword) & (p.current.kind = Lexer.ident) THEN
        constNode := ParseConstDecl(p);
        ExpectToken(p, Lexer.semicolon, "expected ';'");
        IF constTail = NIL THEN constHead := constNode ELSE constTail.next := constNode END;
        constTail := constNode
      ELSIF (section = Lexer.typeKeyword) & (p.current.kind = Lexer.ident) THEN
        typeNode := ParseTypeDecl(p);
        ExpectToken(p, Lexer.semicolon, "expected ';'");
        IF typeTail = NIL THEN typeHead := typeNode ELSE typeTail.next := typeNode END;
        typeTail := typeNode
      ELSIF (section = Lexer.varKeyword)
          & ((p.current.kind = Lexer.ident) OR (p.current.kind = Lexer.leftBracket)) THEN
        varNode := ParseVarDecl(p);
        ExpectToken(p, Lexer.semicolon, "expected ';'");
        IF varTail = NIL THEN varHead := varNode ELSE varTail.next := varNode END;
        varTail := varNode
      ELSIF p.current.kind = Lexer.procedureKeyword THEN
        section := Lexer.eof;
        ParseProcedureInDeclSeq(p, procHead, procTail)
      ELSIF (p.current.kind = Lexer.beginKeyword) OR (p.current.kind = Lexer.endKeyword)
          OR (p.current.kind = Lexer.eof) THEN
        EXIT
      ELSE
        Report(p, "expected a declaration, 'BEGIN' or 'END'");
        SkipTo(p, TRUE);
        IF p.current.kind = Lexer.semicolon THEN Skip(p) END
      END
    END;
    RETURN SemanticActions.NewDeclSeq(constHead, typeHead, varHead, procHead, line, column)
  END ParseDeclSeq;

  (* ---- Imports and modules ---- *)

  PROCEDURE ParseImportList(VAR p: Parser): SyntaxTree.ImportNode;
    VAR
      head, tail, node: SyntaxTree.ImportNode;
      first, alias, moduleName: Names.Name;
      line, column: INTEGER;
  BEGIN
    ExpectToken(p, Lexer.importKeyword, "expected 'IMPORT'");
    head := NIL; tail := NIL;
    LOOP
      line := p.current.line; column := p.current.column;
      ExpectIdent(p, first);
      IF p.current.kind = Lexer.assign THEN
        Advance(p);
        ExpectIdent(p, moduleName);
        alias := first
      ELSE
        moduleName := first; alias := NIL
      END;
      node := SemanticActions.NewImport(alias, moduleName, line, column);
      IF tail = NIL THEN head := node ELSE tail.next := node END;
      tail := node;
      IF alias # NIL THEN AddAlias(p, alias) ELSE AddAlias(p, moduleName) END;
      IF p.current.kind = Lexer.comma THEN Advance(p) ELSE EXIT END
    END;
    ExpectToken(p, Lexer.semicolon, "expected ';'");
    RETURN head
  END ParseImportList;

  PROCEDURE InitParser*(VAR p: Parser; text: Lexer.CharBuffer; length: LONGINT);
  BEGIN
    Lexer.InitScanner(p.scanner, text, length);
    Lexer.NextToken(p.scanner, p.current);
    p.aliases := NIL; p.interfaceText := FALSE; p.pendingFactor := NIL;
    p.recovering := FALSE
  END InitParser;

  (* InitParser for the text of a .sym file (ModuleInterface.Mod) *)
  PROCEDURE InitInterfaceParser*(VAR p: Parser; text: Lexer.CharBuffer; length: LONGINT);
  BEGIN
    InitParser(p, text, length); p.interfaceText := TRUE
  END InitInterfaceParser;

  PROCEDURE ParseModule*(VAR p: Parser): SyntaxTree.ModuleNode;
    VAR
      name, endName: Names.Name;
      imports: SyntaxTree.ImportNode;
      declarations: SyntaxTree.DeclSeqNode;
      statements: SyntaxTree.StatementNode;
      module: SyntaxTree.ModuleNode;
      line, column, endLine, endColumn: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    ExpectToken(p, Lexer.moduleKeyword, "expected 'MODULE'");
    ExpectIdent(p, name);
    ExpectToken(p, Lexer.semicolon, "expected ';'");
    imports := NIL;
    IF p.current.kind = Lexer.importKeyword THEN imports := ParseImportList(p) END;
    declarations := ParseDeclSeq(p);
    statements := NIL;
    IF p.current.kind = Lexer.beginKeyword THEN
      Advance(p); statements := ParseStatementSeq(p)
    END;
    statements := WithInitializers(declarations, statements);
    endLine := 0; endColumn := 0;
    IF p.current.kind = Lexer.endKeyword THEN
      endLine := p.current.line; endColumn := p.current.column
    END;
    ExpectToken(p, Lexer.endKeyword, "expected 'END'");
    ExpectIdent(p, endName);
    (* The module ends at its period, and nothing after it is read: an
       Oberon system text keeps its fonts and other data there (s3's
       ethUnicode.Mod), and Oberon compilers, voc among them, stop at
       the period. *)
    IF p.current.kind # Lexer.period THEN Report(p, "expected '.'") END;
    IF endName # name THEN
      ReportEndName(line, column, "module END identifier does not match its name", endName, name)
    END;
    module := SemanticActions.NewModule(name, imports, declarations, statements, endName, line, column);
    module.endLine := endLine; module.endColumn := endColumn;
    RETURN module
  END ParseModule;

  (* A module's name and import list, and nothing after them: what poc keeps
     of a VAX program's module until it writes it, when it is parsed and
     checked whole again (doc/developer/vms-memory.md, step 5) *)
  PROCEDURE ParseModuleHeader*(VAR p: Parser): SyntaxTree.ModuleNode;
    VAR
      name: Names.Name;
      imports: SyntaxTree.ImportNode;
      line, column: INTEGER;
  BEGIN
    line := p.current.line; column := p.current.column;
    ExpectToken(p, Lexer.moduleKeyword, "expected 'MODULE'");
    ExpectIdent(p, name);
    ExpectToken(p, Lexer.semicolon, "expected ';'");
    imports := NIL;
    IF p.current.kind = Lexer.importKeyword THEN imports := ParseImportList(p) END;
    RETURN SemanticActions.NewModule(name, imports, NIL, NIL, NIL, line, column)
  END ParseModuleHeader;

END Parser.
