MODULE SyntaxTree;

  (* Untyped abstract syntax tree for Oberon-2 (Oberon2.pdf, Appendix B).
     Pure data: one record type per grammar production that carries
     information, related via Oberon-2's own record extension instead of a
     hand-rolled tag+CASE scheme (StatementNode, ExprNode and TypeNode are
     each an extensible family; a later tree-walking phase uses WITH to
     recover the concrete kind).

     Fields named "next" chain sibling nodes into singly-linked lists
     (a StatementSeq, an ExprList, a DeclSeq's four declaration lists,
     and so on); NIL always means "no more" or "absent/optional".

     No symbol resolution, type checking, or constant evaluation happens
     here or when these nodes are built (PLAN.md Phase 2); that is the
     job of SymbolTable.Mod, Types.Mod and ConstantEvaluator.Mod from
     Phase 3 onward. Fields typed INTEGER that record an operator or a
     literal's lexical class (BinaryExprNode.op, UnaryExprNode.op,
     LiteralExprNode.literalKind) hold one of Lexer.Mod's token-kind
     constants, which this module only stores, never interprets; it
     imports Lexer for Lexer.Text, a string literal's text.

     An identifier is a Names.Name, interned (doc/developer/vms-memory.md,
     step 4), NIL where there is none. *)

  IMPORT Lexer, Names;

  CONST
    identLength = 255; (* mirrors Lexer.Mod's own (private) lexeme limit *)

    (* IdentDefNode.exportMark *)
    exportNone* = 0; exportPublic* = 1; exportReadOnly* = 2;

  TYPE

    Node* = POINTER TO NodeDesc;
    Designator* = POINTER TO DesignatorDesc;
    Selector* = POINTER TO SelectorDesc;
    FieldSelector* = POINTER TO FieldSelectorDesc;
    IndexSelector* = POINTER TO IndexSelectorDesc;
    DereferenceSelector* = POINTER TO DereferenceSelectorDesc;
    GuardSelector* = POINTER TO GuardSelectorDesc;
    ExprNode* = POINTER TO ExprNodeDesc;
    BinaryExprNode* = POINTER TO BinaryExprNodeDesc;
    UnaryExprNode* = POINTER TO UnaryExprNodeDesc;
    DesignatorExprNode* = POINTER TO DesignatorExprNodeDesc;
    LiteralExprNode* = POINTER TO LiteralExprNodeDesc;
    NilExprNode* = POINTER TO NilExprNodeDesc;
    SetExprNode* = POINTER TO SetExprNodeDesc;
    SetElementNode* = POINTER TO SetElementNodeDesc;
    StructuredLiteralNode* = POINTER TO StructuredLiteralNodeDesc;
    LiteralElementNode* = POINTER TO LiteralElementNodeDesc;
    IndexRangeNode* = POINTER TO IndexRangeNodeDesc;
    TypeHandle* = POINTER TO TypeHandleDesc;
    TypeNode* = POINTER TO TypeNodeDesc;
    QualidentTypeNode* = POINTER TO QualidentTypeNodeDesc;
    ArrayTypeNode* = POINTER TO ArrayTypeNodeDesc;
    RecordTypeNode* = POINTER TO RecordTypeNodeDesc;
    PointerTypeNode* = POINTER TO PointerTypeNodeDesc;
    ProcedureTypeNode* = POINTER TO ProcedureTypeNodeDesc;
    FieldListNode* = POINTER TO FieldListNodeDesc;
    IdentDefNode* = POINTER TO IdentDefNodeDesc;
    FormalParsNode* = POINTER TO FormalParsNodeDesc;
    FPSectionNode* = POINTER TO FPSectionNodeDesc;
    ReceiverNode* = POINTER TO ReceiverNodeDesc;
    StatementNode* = POINTER TO StatementNodeDesc;
    AssignStatementNode* = POINTER TO AssignStatementNodeDesc;
    CallStatementNode* = POINTER TO CallStatementNodeDesc;
    IfStatementNode* = POINTER TO IfStatementNodeDesc;
    IfBranchNode* = POINTER TO IfBranchNodeDesc;
    CaseStatementNode* = POINTER TO CaseStatementNodeDesc;
    CaseNode* = POINTER TO CaseNodeDesc;
    CaseLabelNode* = POINTER TO CaseLabelNodeDesc;
    WhileStatementNode* = POINTER TO WhileStatementNodeDesc;
    RepeatStatementNode* = POINTER TO RepeatStatementNodeDesc;
    ForStatementNode* = POINTER TO ForStatementNodeDesc;
    LoopStatementNode* = POINTER TO LoopStatementNodeDesc;
    WithStatementNode* = POINTER TO WithStatementNodeDesc;
    WithGuardNode* = POINTER TO WithGuardNodeDesc;
    ExitStatementNode* = POINTER TO ExitStatementNodeDesc;
    ReturnStatementNode* = POINTER TO ReturnStatementNodeDesc;
    ConstDeclNode* = POINTER TO ConstDeclNodeDesc;
    TypeDeclNode* = POINTER TO TypeDeclNodeDesc;
    VarDeclNode* = POINTER TO VarDeclNodeDesc;
    ProcDeclNode* = POINTER TO ProcDeclNodeDesc;
    DeclSeqNode* = POINTER TO DeclSeqNodeDesc;
    ImportNode* = POINTER TO ImportNodeDesc;
    ModuleNode* = POINTER TO ModuleNodeDesc;

    Ident* = ARRAY identLength + 1 OF CHAR;

    NodeDesc* = RECORD
      line*, column*: INTEGER
    END;

    (* Designators (Appendix B: Designator, ExprList) *)

    DesignatorDesc* = RECORD (NodeDesc)
      qualifier*: Names.Name; (* NIL if the designator is unqualified *)
      name*: Names.Name;
      selectors*: Selector
    END;

    SelectorDesc* = RECORD (NodeDesc)
      next*: Selector
    END;

    FieldSelectorDesc* = RECORD (SelectorDesc)
      name*: Names.Name
    END;

    IndexSelectorDesc* = RECORD (SelectorDesc)
      indices*: ExprNode (* ExprList, chained via ExprNode.next *)
    END;

    DereferenceSelectorDesc* = RECORD (SelectorDesc)
    END;

    GuardSelectorDesc* = RECORD (SelectorDesc)
      qualifier*, name*: Names.Name (* the qualident being tested against, v(T) *)
    END;

    (* Expressions (Appendix B: Expr, SimpleExpr, Term, Factor, Set) *)

    ExprNodeDesc* = RECORD (NodeDesc)
      next*: ExprNode (* used only when this node is an element of an
                          ExprList (call arguments, index lists); ignored
                          otherwise *)
    END;

    BinaryExprNodeDesc* = RECORD (ExprNodeDesc)
      op*: INTEGER; (* a Relation, AddOp or MulOp token kind *)
      left*, right*: ExprNode
    END;

    UnaryExprNodeDesc* = RECORD (ExprNodeDesc)
      op*: INTEGER; (* unary plus, minus, or tilde (negation) *)
      operand*: ExprNode
    END;

    DesignatorExprNodeDesc* = RECORD (ExprNodeDesc)
      designator*: Designator;
      hasParens*: BOOLEAN; (* Factor's optional "(" [ExprList] ")" *)
      args*: ExprNode
    END;

    LiteralExprNodeDesc* = RECORD (ExprNodeDesc)
      literalKind*: INTEGER; (* Lexer.integer, .real, .charConst, or .string *)
      lexeme*: Lexer.Text; (* sized to fit, never NIL; a string's only up to identLength characters *)
      string*: Lexer.Text; (* a string's whole text (Lexer.Token.text); NIL for any other literal *)
      isHex*, isLongReal*: BOOLEAN
    END;

    NilExprNodeDesc* = RECORD (ExprNodeDesc)
    END;

    SetExprNodeDesc* = RECORD (ExprNodeDesc)
      elements*: SetElementNode
    END;

    SetElementNodeDesc* = RECORD (NodeDesc)
      low*, high*: ExprNode; (* high is NIL unless the element is a range *)
      next*: SetElementNode
    END;
    (* The base of Types.TypeDesc, so a node can hold the type the checker
       resolved for it although this module cannot import Types, which
       imports it (as Types.ScopeHandle is SymbolTable.ScopeDesc's) *)
    TypeHandleDesc* = RECORD END;
    (* Phase 14: a record or array literal, "T{...}"
       (doc/developer/language-extensions.md, "Record and array literals"). name is
       NIL for a nested literal that leaves out its type's name, "{...}"
       as an element of another literal, which the checker resolves by the
       element's type: a literal of a record or array type, or, for a set
       type, a set constructor that replaces it (LiteralElementNodeDesc.
       value). type is the literal's type, set by the checker (a
       Types.Type). *)
    StructuredLiteralNodeDesc* = RECORD (ExprNodeDesc)
      qualifier*, name*: Names.Name;
      elements*: LiteralElementNode;
      type*: TypeHandle;
      (* read from a .sym file, which writes a constant whole, its hidden
         fields included: the rule that no literal names a field hidden
         where it is written does not apply *)
      fromInterface*: BOOLEAN
    END;
    (* One element of a literal: "field := value" (field NIL for a
       positional element), "[labels]: value" in an array literal (indexes
       its labels, NIL otherwise), and, in a nested "{...}" that turns out
       to be a set constructor, "value .. high" (high NIL otherwise).
       copiesArray as AssignStatementNodeDesc's, for the element's
       assignment. ranges, in an array literal, the indexes the element
       gives, which the checker works out: its labels' values, or the one
       index a positional element takes. *)
    LiteralElementNodeDesc* = RECORD (NodeDesc)
      field*: Names.Name;
      indexes*: CaseLabelNode;
      value*, high*: ExprNode;
      copiesArray*: BOOLEAN;
      ranges*: IndexRangeNode;
      next*: LiteralElementNode
    END;
    (* Indexes low..high of an array literal, low <= high *)
    IndexRangeNodeDesc* = RECORD
      low*, high*: LONGINT;
      next*: IndexRangeNode
    END;

    (* Types (Appendix B: Type, FieldList) *)

    TypeNodeDesc* = RECORD (NodeDesc)
    END;

    QualidentTypeNodeDesc* = RECORD (TypeNodeDesc)
      qualifier*, name*: Names.Name
    END;

    ArrayTypeNodeDesc* = RECORD (TypeNodeDesc)
      lengths*: ExprNode; (* ConstExpr list; NIL means an open array *)
      elementType*: TypeNode
    END;

    RecordTypeNodeDesc* = RECORD (TypeNodeDesc)
      baseType*: QualidentTypeNode; (* NIL if no base type was named *)
      fields*: FieldListNode;
      endLine*, endColumn*: INTEGER (* its END; 0 when a parse error left it out *)
    END;

    PointerTypeNodeDesc* = RECORD (TypeNodeDesc)
      base*: TypeNode
    END;

    ProcedureTypeNodeDesc* = RECORD (TypeNodeDesc)
      formals*: FormalParsNode (* NIL if no formal parameter list at all *)
    END;

    FieldListNodeDesc* = RECORD (NodeDesc)
      names*: IdentDefNode; (* NIL for an empty field list *)
      type*: TypeNode;
      (* Phase 11 D17: "f, g: T := e" - one copy of e for each name, in
         order, linked by their next; NIL without an initializer, and for
         the elided initializer of a .sym file ("f: T := ..", which says
         only that there is one). initializerLine is the position of the
         ":=", 0 without an initializer. *)
      initializers*: ExprNode;
      initializerLine*, initializerColumn*: INTEGER;
      (* set by the checker, as AssignStatementNodeDesc.copiesArray *)
      copiesArray*: BOOLEAN;
      next*: FieldListNode
    END;

    IdentDefNodeDesc* = RECORD (NodeDesc)
      name*: Names.Name;
      exportMark*: INTEGER; (* exportNone, exportPublic, or exportReadOnly *)
      next*: IdentDefNode
    END;

    (* Formal parameters and receivers (Appendix B: FormalPars, FPSection,
       Receiver) *)

    FormalParsNodeDesc* = RECORD (NodeDesc)
      sections*: FPSectionNode;
      returnType*: QualidentTypeNode (* NIL for a proper procedure *)
    END;

    FPSectionNodeDesc* = RECORD (NodeDesc)
      isVar*: BOOLEAN;
      names*: IdentDefNode; (* plain idents; exportMark is exportNone, or
        exportReadOnly for a read-only parameter, "x-" *)
      type*: TypeNode;
      next*: FPSectionNode
    END;

    ReceiverNodeDesc* = RECORD (NodeDesc)
      isVar*: BOOLEAN;
      name*, typeName*: Names.Name
    END;

    (* Statements (Appendix B: StatementSeq, Statement, Case, CaseLabels,
       Guard) *)

    StatementNodeDesc* = RECORD (NodeDesc)
      next*: StatementNode
    END;

    AssignStatementNodeDesc* = RECORD (StatementNodeDesc)
      target*: Designator;
      value*: ExprNode;
      (* set by the checker (Phase 11, A21) when the array on the right is
         not of the target's own type but one Types.ArrayAssignable takes: the
         backend copies its bytes instead of loading and storing a value *)
      copiesArray*: BOOLEAN;
      (* Phase 11 A23: non-zero for an assignment Parser.ParseVarDecl made
         from a variable's initializer ("VAR x: T := e") and moved to the
         front of its body - the position of its ":=", which the checker
         uses to allow only names declared before it *)
      initializerLine*, initializerColumn*: INTEGER
    END;

    CallStatementNodeDesc* = RECORD (StatementNodeDesc)
      designator*: Designator;
      hasParens*: BOOLEAN;
      args*: ExprNode
    END;

    IfStatementNodeDesc* = RECORD (StatementNodeDesc)
      branches*: IfBranchNode; (* IF, then each ELSIF, in source order *)
      elseBody*: StatementNode
    END;

    IfBranchNodeDesc* = RECORD (NodeDesc)
      condition*: ExprNode;
      body*: StatementNode;
      next*: IfBranchNode
    END;

    CaseStatementNodeDesc* = RECORD (StatementNodeDesc)
      selector*: ExprNode;
      cases*: CaseNode;
      elseBody*: StatementNode;
      (* elseBody alone can't distinguish "no ELSE clause at all" from an
         explicit-but-empty "ELSE END" - Oberon-2's grammar allows a
         StatementSequence to parse to NIL either way (Parser.ParseState-
         mentSeq returns NIL for zero statements). The two are NOT
         semantically the same: the report's own CASE statement (9.5)
         traps at run time only when no label matches *and there is no
         ELSE clause*; an explicit empty ELSE means "do nothing",
         matching voc's own OPV.Mod:717 CaseStat, which gates its
         unconditional "__CASECHK" trap on whether an ELSE branch is
         present at all, not on whether its body has any statements. *)
      hasElse*: BOOLEAN
    END;

    CaseNodeDesc* = RECORD (NodeDesc)
      labels*: CaseLabelNode;
      body*: StatementNode;
      next*: CaseNode
    END;

    CaseLabelNodeDesc* = RECORD (NodeDesc)
      low*, high*: ExprNode; (* high is NIL unless the label is a range *)
      next*: CaseLabelNode
    END;

    WhileStatementNodeDesc* = RECORD (StatementNodeDesc)
      condition*: ExprNode;
      body*: StatementNode
    END;

    RepeatStatementNodeDesc* = RECORD (StatementNodeDesc)
      body*: StatementNode;
      condition*: ExprNode
    END;

    ForStatementNodeDesc* = RECORD (StatementNodeDesc)
      variable*: Names.Name;
      start*, stop*, step*: ExprNode; (* step is NIL when BY was omitted *)
      body*: StatementNode
    END;

    LoopStatementNodeDesc* = RECORD (StatementNodeDesc)
      body*: StatementNode
    END;

    WithStatementNodeDesc* = RECORD (StatementNodeDesc)
      guards*: WithGuardNode;
      elseBody*: StatementNode;
      (* As CaseStatementNodeDesc.hasElse: elseBody is NIL both when there
         is no ELSE clause and for an explicit empty "ELSE END", but only
         the first traps at run time when no guard matches (9.11; voc's
         OPV.Mod WITH statement gates its trap on the ELSE being present,
         not on its body having statements). *)
      hasElse*: BOOLEAN
    END;

    WithGuardNodeDesc* = RECORD (NodeDesc)
      variableQualifier*, variableName*: Names.Name;
      typeQualifier*, typeName*: Names.Name;
      body*: StatementNode;
      next*: WithGuardNode
    END;

    ExitStatementNodeDesc* = RECORD (StatementNodeDesc)
    END;

    ReturnStatementNodeDesc* = RECORD (StatementNodeDesc)
      value*: ExprNode (* NIL for a bare RETURN *)
    END;

    (* Declarations and modules (Appendix B: DeclSeq, ConstDecl, TypeDecl,
       VarDecl, ProcDecl, ForwardDecl, ImportList, Module) *)

    ConstDeclNodeDesc* = RECORD (NodeDesc)
      name*: IdentDefNode;
      value*: ExprNode;
      next*: ConstDeclNode
    END;

    TypeDeclNodeDesc* = RECORD (NodeDesc)
      name*: IdentDefNode;
      type*: TypeNode;
      next*: TypeDeclNode
    END;

    VarDeclNodeDesc* = RECORD (NodeDesc)
      names*: IdentDefNode;
      type*: TypeNode;
      (* Phase 11 A23: "VAR x, y: T := e" - one assignment per name, each
         with its own copy of e, in order; NIL without an initializer.
         Parser.ParseDeclSeq's caller puts them at the front of the body. *)
      initializers*: StatementNode;
      (* "[conv, name] x: T" (doc/developer/language-extensions.md, "External
         variables"): storage another language defines; both NIL without
         the attribute, externalName NIL too when it gives no name *)
      externalConvention*, externalName*: Names.Name;
      next*: VarDeclNode
    END;

    ProcDeclNodeDesc* = RECORD (NodeDesc)
      isForward*: BOOLEAN;
      isExternal*: BOOLEAN; (* PLAN.md Phase 6: "PROCEDURE [conv] Name(...);" *)
      externalConvention*, externalName*: Names.Name; (* NIL unless isExternal *)
      receiver*: ReceiverNode; (* NIL for a non-bound procedure *)
      name*: IdentDefNode;
      formals*: FormalParsNode; (* NIL if no formal parameter list at all *)
      declarations*: DeclSeqNode; (* NIL for a ForwardDecl or an external decl *)
      statements*: StatementNode; (* NIL for a ForwardDecl, an external decl, or an empty body *)
      endName*: Names.Name; (* NIL for a ForwardDecl or an external decl *)
      endLine*, endColumn*: INTEGER; (* its END keyword; 0 for a ForwardDecl or an external decl.
                                       Where a function that reaches END traps (Phase 12 step 1) *)
      next*: ProcDeclNode
    END;

    DeclSeqNodeDesc* = RECORD (NodeDesc)
      (* Parser.ParseDeclSeq accepts CONST/TYPE/VAR keyword sections in
         any order, repeated/interleaved arbitrarily (as Oberon2.pdf 10's
         grammar allows), and, as poc's extension, after and between
         procedures too (doc/developer/language-extensions.md, "Declarations after
         procedures"), but still sorts every declaration into one of these
         four separately-typed lists by kind - each stays in its own
         textual order, but the *relative* order between, say, a CONST and
         a PROCEDURE that were actually interleaved in the source is not
         tracked structurally here. SemanticActions.CheckDeclarations
         recovers it at resolution time instead, via a merge keyed on each
         node's own line/column (NodeDesc, set by New*Decl) - cheaper than
         restructuring these into one polymorphic list, and leaves every
         other reader of this DeclSeqNode (ModuleInterface.Mod, Poc.Mod's
         -dump-layout) untouched, since none of them care about
         cross-kind order. *)
      constDecls*: ConstDeclNode;
      typeDecls*: TypeDeclNode;
      varDecls*: VarDeclNode;
      procDecls*: ProcDeclNode (* ProcDecl and ForwardDecl nodes, in order *)
    END;

    ImportNodeDesc* = RECORD (NodeDesc)
      alias*: Names.Name; (* NIL if no "ident :=" alias was given *)
      moduleName*: Names.Name;
      next*: ImportNode
    END;

    ModuleNodeDesc* = RECORD (NodeDesc)
      name*: Names.Name;
      imports*: ImportNode;
      declarations*: DeclSeqNode;
      statements*: StatementNode;
      endName*: Names.Name;
      endLine*, endColumn*: INTEGER (* its END; 0 when a parse error left it
                                       out, and for ParseModuleHeader's *)
    END;

END SyntaxTree.
