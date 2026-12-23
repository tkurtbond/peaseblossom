MODULE VaxCodeGenerator;

  (* Writes one module as VAX MACRO-32 source (PLAN.md Phase 15;
     doc/developer/vax-macro32-backend.md, the design). Steps 2 to 7 of
     the design's section 12: a module's layout (section 6) - the title,
     the module key, the three program sections, and the initializer
     <MODULE>_INIT (section 5), which runs the body once, behind a flag;
     straight-line code: the module's variables, and assignments of
     integer, CHAR, BOOLEAN and SET expressions (section 8); control flow
     (step 4); procedures, calls and external ["VMS"] procedures (step 5,
     section 7); fixed arrays, records without a base type, and strings
     (step 6); the slice's predeclared procedures (steps 7 and 7b); and
     several modules and the program's start (step 8, section 6). Then
     Phase 16 step 3's (section 14): open arrays (item 1); pointers, NIL,
     NEW and the type descriptors (items 3 and 4); a VAR record
     parameter's type tag (item 5); extension, IS, type guards and WITH;
     type-bound procedures (item 6); procedure values (item 7); nested
     procedures (item 8); reals (item 9); the real POC_TRAP and POC_HALT
     (item 10); ASSERT and SYSTEM.SET64 (item 11); and SYSTEM.BYTE
     parameters.

     A module needing more - a predeclared procedure outside the slice, or
     a type outside the slice, such as a record with field initializers
     (Phase 16) - is reported as a construct the backend cannot lower yet,
     at its position, and unsupportedCount counts them, as
     LLVMCodeGenerator's does; VaxToolchainDriver then deletes what was
     written. Constants need no code, and types only their descriptors.

     Procedures (section 7) use the calling standard's one mechanism. An
     exported procedure is .ENTRY, a private one a local label and .WORD of
     its mask. Its frame holds its locals below FP, cleared on entry, and
     below them the slots for spilled registers and argument lists; the
     n-th parameter is at 4n(AP), its value or, for a VAR or a HUGEINT
     one, its address. A value parameter the body may change is copied to
     the frame on entry, the argument list being read-only to the callee.
     A call evaluates its arguments left to right into a list in the
     frame, then CALLG (CALLS #0 without arguments); R0 and R1 are moved
     up first, R2-R5 surviving it. A procedure value is the address of a
     procedure's entry mask; a call through one loads it into R2-R5 and
     checks it for NIL before the arguments, then CALLG list, (Rn). A
     nested procedure is lifted to a procedure of its own that takes, after
     its parameters, the address of each variable of the enclosing
     procedures it needs, with a tag or lengths as a parameter of its kind
     has them (NestedProcedures.Analyze, as on LLVM). A function's value comes back in R0 as
     a longword, a HUGEINT in R0 and R1. HUGEINT *, DIV and MOD call poc's
     runtime (POC_HMUL, POC_HDIV, POC_HMOD), and the traps POC_TRAP,
     declared .EXTERNAL, as is every external procedure called. A symbol
     outside the module is named in general mode, G^, which the linker
     makes relative or absolute (decided with the user 2026-10-06, section
     7), so that a routine in a shareable image such as LIBRTL is reached.

     Every symbol is uppercase and checked against MACRO's 31 characters
     (section 3.1): the initializer's by VaxTypes.MakeInitSymbol, a
     variable's or a procedure's by VaxTypes.Enter, which also refuses two names with one
     symbol (section 5); poc's own labels are local symbols, L_<n> or
     L_<WORD>, never global. An exported variable is a global symbol
     ("::"), any other a local one.

     Expressions. An operand is an immediate, a memory location (a
     variable, or a slot of the frame) or a register. A constant
     expression is folded by ConstantEvaluator to one immediate. Values
     are computed in R0-R5 (section 7), a HUGEINT in a pair Rn, Rn+1, low
     longword first; when none is free the oldest register in use is
     spilled to a longword slot below FP, which RET frees. The body is
     generated into a list before anything is written, so that the
     .ENTRY's register mask (R2-R5 as used) and the frame's size are known.

     Integer arithmetic is at the operation's type's own width (decided
     with the user 2026-10-06, the design's section 11, question 4) -
     ADDB3, ADDW3, ADDL3 - with the integer overflow trap off (the entry
     mask's IV bit clear, section 7), so it wraps at that width as poc
     promises. A narrower operand is first sign-extended (CVTBW, CVTBL,
     CVTWL). DIV and MOD floor: DIVx3 truncates, then the LLVM backend's
     correction (LLVMCodeGenerator.GenerateDivMod), the remainder by
     multiplying back. A HUGEINT adds and subtracts in longword pairs
     (ADDL2/ADWC, SUBL2/SBWC) and compares high longwords signed, then
     low ones unsigned (section 4); its *, DIV and MOD are calls to poc's
     runtime. The last operation of an
     assignment's value writes the variable itself when its size is the
     variable's: x := y + z is one ADDW3.

     Reals (section 14, item 9): a REAL is an F_floating longword, a
     LONGREAL a G_floating quadword, in a register pair as a quadword is,
     passed by the address of a copy as a HUGEINT is, and returned in R0
     and R1. Arithmetic is ADDF3, MULG2 and the like, at the wider type of
     the two, an integer converted by CVT, or a quadword by POC_QTOG; a
     relation is CMPF or CMPG, with the signed branches. A constant is
     an immediate MACRO converts, written as the numeral was (RealConstant).
     ENTIER is CVTxL, floored, or POC_ENTIERQ for a quadword LONGINT. A
     real overflow or division by zero is the hardware's floating fault,
     not a trap of poc's.

     A relation, IN or "~" gives a BOOLEAN byte, 0 or 1, by a byte
     branch over a fixed few bytes; "&" and OR short-circuit, the right
     operand skipped by an inverted branch over JMP L^<label> unless it is
     a variable or a constant, whose few bytes a byte branch skips
     (section 3). A SET is a longword: + BIS, - BIC, * BIC of the
     complement, / XOR; a constructor's variable element e is ASHL e, #1,
     a range lo..hi the bits ASHL lo, #-1 has and ASHL hi, #-2 has not.

     Arrays and records (step 6). A field is a displacement; reached
     through a parameter's address, @n(AP), that address is moved to a
     register first. A constant index is a displacement too; any other is
     a longword in a register of its own, checked against the length
     (POC_TRAP, code 2), then the register of index mode, base[Rx], for an
     element of 1, 2 or 4 bytes, or scaled and made the element's address
     (MOVAB base[Rx], Rx) for any other. Those registers are pinned while
     the rest of the statement is evaluated. A whole array or record is
     copied by MOVC3, a string constant assigned by MOVC5, its characters
     then zeros, both in pieces of at most 65535 bytes; a body that moves
     so saves R2-R5. An array or record value parameter is passed by its
     address and copied by the callee on entry, unless read-only. String
     constants are in POC_CONST, and two strings are compared by a call
     of POC_STRCMP, the routine Phase 16's.

     Predeclared procedures (steps 7 and 7b, section 8): ABS, ODD, CHR, ORD,
     CAP, SHORT and LONG in a few instructions each; INC and DEC as an
     assignment's last operation, in place, at the variable's width; INCL
     and EXCL by BISL2 and BICL2 of the element's mask; ASH by ASHL or
     ASHQ, a wide count first limited; COPY by one MOVC5 of the characters
     before x's 0X (counted by LOCC), at most LEN(v) - 1, then 0X, or in
     pieces past 65535; HALT by a call of POC_HALT (rtl/vax/PocRtl.mar);
     ASSERT by a branch on its condition over trap 10 (section 14, item
     11). With -range-checks (rangeChecks) CHR of a value outside 0..255,
     and SHORT or the predeclared VAL of one that does not fit, trap. *)

  IMPORT Names, Diagnostics, Lexer, SyntaxTree, SymbolTable, Types, ConstantEvaluator, SemanticActions,
    ModuleInterface, DecimalToDouble, MethodSlots, VaxTypes, VaxImage, VaxInstructions, VaxEncoder, NestedProcedures;

  CONST
    tab = 9X;
    (* OperandDesc.kind *)
    immediate = 0; memory = 1; register = 2;
    firstScratch = 0; lastScratch = 5; (* R0-R5, the design's section 7 *)
    maxSlots = 256; (* longwords of the frame for spilled registers and argument lists *)
    (* LocalDesc.where *)
    inFrame = 0; byValue = 1; byReference = 2;
    inFrameAddress = 3; (* an open-array value parameter copied to the stack: its address at offset(FP) *)
    clearByCLR = 64; (* bytes of locals cleared by CLRQ and CLRL; more by MOVC5 *)
    maxDefinite = 32; (* the locals DefiniteAssignment follows, one SET's worth; the rest are cleared *)
    maxMove = 65535; (* bytes one MOVC3 or MOVC5 moves, its length a word *)
    realTextLength = 32; (* an immediate real's text: a longer numeral is written by its value *)
    (* a unit of POC_TRAP's code's high word, which chooses its message:
       1 for code 14, CHR's, 2 the predeclared VAL's, neither SHORT's; n + 1
       for code 10, ASSERT(x, n)'s, "assertion failed (n)" (section 14,
       items 10 and 11) *)
    messageWord = 65536;
    collectorModule = "GarbageCollectedHeap"; (* rtl/vax's, which NEW allocates from *)
    (* the program's start's condition handler, in PocRtl.mar, which writes
       Out's and Err's lines before a severe condition's traceback (PLAN.md,
       bug 35) *)
    linesHandler = "POC_LINES_HANDLER";
    (* a variable's or constant's DST record type, its VAX data type
       (doc/developer/vax-dst-records.md, section 6.1), or DST$K_BOOL *)
    dtypeBU = 2; dtypeWU = 3; dtypeLU = 4; dtypeQU = 5; dtypeB = 6; dtypeW = 7; dtypeL = 8; dtypeQ = 9;
    dtypeF = 10; dtypeT = 14; dtypeG = 27; dstBoolean = 158;
    (* its value flags (section 5.1): a literal; at an address; at a
       displacement from FP, from AP, or through the address at either *)
    literalValue = 0; staticAddress = 1; onFP = 0D9H; onAP = 0C9H; throughAP = 0CDH; throughFP = 0DDH;

  TYPE
    Operand = POINTER TO OperandDesc;
    OperandDesc = RECORD
      kind: INTEGER;
      type: Types.Type;
      value: LONGINT; (* immediate, not a SET *)
      constant: Types.Value; (* immediate integer of a constant expression: its value, which
                                Types.ConstantOperandType types next to a CARD (section 20) *)
      bits, bitsHigh: SET; (* immediate SET, or SYSTEM.SET64's low and high longwords *)
      realText: VaxInstructions.Text; (* immediate REAL or LONGREAL: its MACRO-32 text (RealConstant),
                                        never changed in place; else NIL *)
      symbol: VaxTypes.Symbol; (* memory: a variable; empty for the frame *)
      outside: BOOLEAN; (* memory: symbol is another module's, G^symbol (section 7) *)
      offset: LONGINT; (* memory: from symbol, or from FP, AP or baseOp's register *)
      onAP: BOOLEAN; (* memory without a symbol: offset(AP), a parameter *)
      deferred: BOOLEAN; (* memory on AP: @offset(AP), the operand's address there *)
      baseOp: Operand; (* memory: offset(Rn), Rn this register, holding an address *)
      ownsBase: BOOLEAN; (* releasing the operand releases baseOp *)
      index: Operand; (* memory: a register, Rx, for index mode, ...[Rx] *)
      ownsIndex: BOOLEAN; (* releasing the operand releases index *)
      slot, slots: INTEGER; (* memory: the frame's slots it holds, slot -1 if none *)
      reg: INTEGER; (* register: Rn, with Rn+1 for a quadword *)
      pinned: BOOLEAN; (* not to be spilled now *)
      standIn: BOOLEAN; (* Dummy's, for what was reported *)
      (* an open array (section 14): the length of its first open
         dimension, a longword in memory, the next dimensions' in the
         longwords after it; NIL for any other operand *)
      lens: Operand;
      nextLive: Operand
    END;

    (* Where a procedure's parameter or local variable is: in the frame at
       offset from FP; its value at offset from AP; or its address there *)
    Local = POINTER TO LocalDesc;
    (* A call of a type-bound procedure, v.P(...) or v.P^(...) (section 14,
       item 6): d with its selectors up to stop, P's name, the receiver,
       whose static type is a pointer (pointer) or a record; rec the
       record P is looked up on; called the procedure whose signature the
       call takes, owner the record declaring it, called directly unless
       indirect, through slot of the ProcTab of the receiver's tag; the tag
       is a VAR record parameter's own (fromParam), the block's (fromBlock),
       or rec's descriptor *)
    MethodTarget = POINTER TO MethodTargetDesc;
    MethodTargetDesc = RECORD
      d: SyntaxTree.Designator; obj: SymbolTable.Object; stop: SyntaxTree.Selector;
      rec, owner: Types.RecordType; called: Types.Method;
      pointer, fromParam, fromBlock, indirect: BOOLEAN; slot: INTEGER
    END;

    (* Inside WITH v: T DO, v's static type is T (T's record for a VAR
       record parameter) *)
    (* A procedure nested in the one being generated, and its symbol
       (section 14, item 8) *)
    NestedSym = POINTER TO NestedSymDesc;
    NestedSymDesc = RECORD
      np: NestedProcedures.NestedProc;
      symbol: VaxTypes.Symbol;
      full: ARRAY 3 * 256 + 3 OF CHAR; (* <root's full name>.<Inner>... *)
      next: NestedSym
    END;

    (* under -trap-location, what a trap's message says it is in, L_WHERE_<n> *)
    Where = POINTER TO WhereDesc;
    WhereDesc = RECORD
      label: ARRAY 16 OF CHAR;
      text: ARRAY 3 * 256 + 16 OF CHAR;
      next: Where
    END;

    (* A record type and its type for the debugger, made once a module *)
    DebugRecord = POINTER TO DebugRecordDesc;
    DebugRecordDesc = RECORD
      rec: Types.RecordType;
      spec: VaxImage.TypeSpec;
      next: DebugRecord
    END;

    Narrowing = POINTER TO NarrowingDesc;
    NarrowingDesc = RECORD
      obj: SymbolTable.Object;
      type: Types.Type;
      next: Narrowing
    END;

    LocalDesc = RECORD
      obj: SymbolTable.Object;
      where: INTEGER;
      offset: LONGINT;
      copyFrom: LONGINT; (* a copied parameter's offset from AP, else 0 *)
      lenOffset: LONGINT; (* an open-array parameter: its first length's offset from AP, else 0 *)
      tagOffset: LONGINT; (* a VAR record parameter: its tag's offset from AP, else 0 *)
      (* a declared local, inFrame and not a copy: whether the entry
         clears it, FALSE only for one surely assigned before it is read
         (PLAN.md, item 21, H; DefiniteAssignment) *)
      clear: BOOLEAN;
      next: Local
    END;

    (* An object of an imported module the module refers to, and that
       module's name: whose "Module.name" its symbol is made from *)
    Home = POINTER TO HomeDesc;
    HomeDesc = RECORD
      obj: SymbolTable.Object;
      module: SyntaxTree.Ident;
      next: Home
    END;

    (* An external symbol the module refers to, declared .EXTERNAL *)
    External = POINTER TO ExternalDesc;
    ExternalDesc = RECORD
      name: VaxTypes.Symbol;
      next: External
    END;

    (* A string constant in POC_CONST, size bytes long: its characters, then
       0X to the end *)
    StringConstant = POINTER TO StringConstantDesc;
    StringConstantDesc = RECORD
      text: Lexer.Text;
      size: LONGINT;
      label: ARRAY 16 OF CHAR;
      next: StringConstant
    END;

    (* A structured constant in POC_CONST (Phase 14, a record or an array
       whose elements are constant): its bytes, of type, laid out as a
       variable of it is (WriteStructured) *)
    StructuredConstant = POINTER TO StructuredConstantDesc;
    StructuredConstantDesc = RECORD
      value: Types.Value;
      type: Types.Type;
      label: ARRAY 16 OF CHAR;
      next: StructuredConstant
    END;

    (* A record type with field initializers whose initialization
       procedure the module defines (Phase 11 D17, as on LLVM): wanted
       once it is needed, emitted once written *)
    (* which of the frame's slots are in use *)
    SlotsInUse = ARRAY maxSlots OF BOOLEAN;

    InitRecord = POINTER TO InitRecordDesc;
    InitRecordDesc = RECORD
      rec: Types.RecordType;
      wanted, emitted: BOOLEAN;
      next: InitRecord
    END;

    (* A type descriptor the module writes in POC_ADDR (section 14, item
       4; section 18, proposal 5): a record's, or, for the arrays NEW allocates whose elements hold
       pointers, their element type's (rec NIL) *)
    TypeDescriptor = POINTER TO TypeDescriptorDesc;
    TypeDescriptorDesc = RECORD
      rec: Types.RecordType;
      elem: Types.Type;
      label: VaxTypes.Symbol;
      global: BOOLEAN; (* a record named at the module's level: label::, for its importers *)
      next: TypeDescriptor
    END;

    (* One line of what is written: a label, an instruction or directive,
       or a comment (VaxInstructions) *)
    Instruction = VaxInstructions.Line;
    OperandSpecifier = VaxInstructions.Specifier;
    DirectiveItem = VaxInstructions.Item;

  VAR
    unsupportedCount*: INTEGER;
    rangeChecks*: BOOLEAN; (* -range-checks: CHR, SHORT or VAL of a value that does not fit traps (code 14) *)
    (* -trap-location: a trap's message names its file, line, column and
       procedure, as on LLVM (section 14, item 10) *)
    trapLocation*: BOOLEAN;
    (* poc -g: the debugger's descriptions of variables and constants are
       made (DataSymbol lines, VaxImage's variables and their types); without
       it nothing reads them (VaxObjectWriter writes them only for -g, and
       MACRO-32 does not show them), and they were a sixth of what the
       400-procedure program of tools/compile-speed kept live (PLAN.md,
       "Ongoing implementation enhancements" 21) *)
    describeForDebugger*: BOOLEAN;
    (* the global symbols of every module written in one run, a program's
       or -compile's, or NIL (section 5.1, layer 2, for modules compiled
       from source together): two exports of different modules with one
       symbol are an error at the second, not a silent binding at link *)
    programNames*: VaxTypes.NameTable;
    (* 2^31 and 2^32, computed at the start, not constants: under -O2 a
       constant past MAX(LONGINT) is a HUGEINT, and poc's own source must
       type-check under -O2 (AGENTS.md, "How poc itself is built"); poc runs
       built under -OC, where they are exact *)
    two31, two32: LONGINT;
    (* the program may allocate (NEW), so its start initializes rtl/vax's
       GarbageCollectedHeap and gives it the stack's base, as on LLVM
       (section 15, proposal 9); set by the driver before the main module
       is written, also when only a module from a library calls NEW, as its
       library's manifest says (Poc.VaxProgramUsesCollector) *)
    withCollector*: BOOLEAN;
    (* the module last written calls the collector (NEW or SYSTEM.NEW), for
       its library's manifest (PLAN.md, "Ongoing bug fixing", 11); its
       start's setup of the collector does not count *)
    allocates*: BOOLEAN;
    (* the program contains Modules, so every module written has a
       descriptor, which its initializer registers (section 19.5,
       proposals 2 to 4); set by the driver before any module is written *)
    withModules*: BOOLEAN;
    (* an object or image is wanted, so VaxEncoder encodes each module's
       lines as they are written, and drops them unless keepLines, when
       its MACRO-32 is wanted too (doc/developer/vms-memory.md, step 6);
       set by the driver before a module is written *)
    encodeAsWritten*, keepLines*: BOOLEAN;

    (* the module being generated *)
    module: SyntaxTree.ModuleNode;
    scope, moduleScope: SymbolTable.Scope; (* scope: the procedure's, or the module's *)
    names: VaxTypes.NameTable;
    (* the 4-byte integer type, for a register or a slot of a longword
       (an index, an address, half a quadword): LONGINT under -O2, INTEGER
       under -OC (VaxTypes.Longword) *)
    longword: Types.Type;
    (* the variables a WITH arm narrows, innermost first (section 14,
       item 11's extension step), as LLVM's Codegen.narrowings *)
    narrowings: Narrowing;
    debugRecords: DebugRecord; (* the module's record types described for the debugger *)
    first, last: Instruction;
    (* the module's lines, from the first; and the line being written,
       pendingLength characters of pending (PutText) *)
    out, outLast: Instruction;
    pending: VaxInstructions.Text; pendingLength: LONGINT;
    nextLabel: INTEGER;
    free, used: SET; (* registers free now; registers written *)
    live: Operand; (* registers in use, oldest first *)
    slotUsed: SlotsInUse;
    frameSlots: INTEGER; (* the most slots in use at once *)
    loopExit: ARRAY 16 OF CHAR; (* the innermost LOOP's end, for EXIT *)
    usesTrap: BOOLEAN; (* a trap calls POC_TRAP with the module's name *)
    (* the procedure being generated, "Module.P" or "Module.P.Inner" as
       LLVM names it, empty in the module body; its L_WHERE_<n>, or empty
       until a trap under -trap-location needs it; and the module's, in
       the order made *)
    procedureName: ARRAY 3 * 256 + 3 OF CHAR;
    whereLabel: ARRAY 16 OF CHAR;
    wheres, wheresLast: Where;
    whereCount: INTEGER;
    externals: External;
    homes: Home; (* the imported variables and procedures it uses *)
    strings: StringConstant; (* in the order of first use *)
    structureds: StructuredConstant; (* in the order of first use *)
    initRecords: InitRecord; (* the records whose initialization procedures it defines *)
    anonymousInits: INTEGER; (* the -anon<n> names made *)
    descriptors: TypeDescriptor; (* in the order they were needed *)
    descriptorCount: INTEGER; (* the labels L_TD_<n> and L_AD_<n> made *)
    code, codeLast: Instruction; (* the procedures, written before the initializer *)
    outEncoded: Instruction; (* the last line of out encoded, NIL before the first or when out is dropped *)
    (* the module-level or type-bound procedure being generated, as the
       root of the tree of those nested in it, and their symbols; NIL
       outside one (section 14, item 8) *)
    nestedRoot: NestedProcedures.NestedProc;
    nestedSyms: NestedSym;
    (* the procedure being generated *)
    locals: Local;
    localSize: LONGINT; (* bytes of locals below FP, a multiple of 4; the slots are below them *)
    (* DefiniteAssignment's locals, at most maxDefinite, by their names,
       and those of them a read may find not surely assigned *)
    definiteNames: ARRAY maxDefinite OF Names.Name;
    definiteCount: INTEGER;
    mustClear: SET;
    resultType: Types.Type; (* a function's, else NIL *)

  (* ---- The module's lines, printed when it is done ---- *)

  (* l, at the end of the module's lines *)
  PROCEDURE AppendOut(l: Instruction);
  BEGIN
    IF outLast = NIL THEN out := l ELSE outLast.next := l END;
    outLast := l
  END AppendOut;

  (* s, at the end of the line being written *)
  PROCEDURE PutText(s: ARRAY OF CHAR);
    VAR i, j: LONGINT; longer: VaxInstructions.Text;
  BEGIN
    i := 0;
    WHILE (i < LEN(s)) & (s[i] # 0X) DO
      IF pendingLength + 1 >= LEN(pending^) THEN
        NEW(longer, 2 * LEN(pending^));
        j := 0; WHILE j < pendingLength DO longer[j] := pending[j]; INC(j) END;
        pending := longer
      END;
      pending[pendingLength] := s[i]; INC(pendingLength); INC(i)
    END;
    pending[pendingLength] := 0X
  END PutText;

  (* The line being written, ended *)
  PROCEDURE EndLine;
  BEGIN
    AppendOut(VaxInstructions.Verbatim(pending^));
    pendingLength := 0; pending[0] := 0X
  END EndLine;

  PROCEDURE PutLabel(label: ARRAY OF CHAR);
  BEGIN
    AppendOut(VaxInstructions.Label(label))
  END PutLabel;

  (* The list from first on, at the end of the module's lines *)
  PROCEDURE PutLines(first: Instruction);
  BEGIN
    WHILE first # NIL DO AppendOut(first); first := first.next END
  END PutLines;

  (* The lines out has gained since the last call, encoded, when
     encodeAsWritten, and dropped unless keepLines *)
  PROCEDURE EncodeOut;
  BEGIN
    IF encodeAsWritten THEN
      IF outEncoded = NIL THEN VaxEncoder.EncodeLines(out) ELSE VaxEncoder.EncodeLines(outEncoded.next) END;
      IF keepLines THEN outEncoded := outLast ELSE out := NIL; outLast := NIL END
    END
  END EncodeOut;

  (* A procedure's lines, from lines to linesLast, at the end of the
     module's procedures: encoded at once, ahead of their place, when
     encodeAsWritten (VaxEncoder.EncodeAside), and kept unless only the
     encoding is wanted *)
  PROCEDURE AddProcedure(lines, linesLast: Instruction);
  BEGIN
    IF encodeAsWritten THEN VaxEncoder.EncodeAside(lines, "POC_CODE") END;
    IF ~encodeAsWritten OR keepLines THEN
      IF code = NIL THEN code := lines ELSE codeLast.next := lines END;
      codeLast := linesLast
    END
  END AddProcedure;

  PROCEDURE Uppercase(s: ARRAY OF CHAR; VAR u: ARRAY OF CHAR);
    VAR i: INTEGER; ch: CHAR;
  BEGIN
    i := 0;
    WHILE (i < LEN(s)) & (s[i] # 0X) & (i < LEN(u) - 1) DO
      ch := s[i];
      IF (ch >= "a") & (ch <= "z") THEN ch := CHR(ORD(ch) - ORD("a") + ORD("A")) END;
      u[i] := ch; INC(i)
    END;
    u[i] := 0X
  END Uppercase;

  PROCEDURE Append(VAR s: ARRAY OF CHAR; t: ARRAY OF CHAR);
    VAR i, j: INTEGER;
  BEGIN
    i := 0;
    WHILE s[i] # 0X DO INC(i) END;
    j := 0;
    WHILE (j < LEN(t)) & (t[j] # 0X) & (i < LEN(s) - 1) DO s[i] := t[j]; INC(i); INC(j) END;
    s[i] := 0X
  END Append;

  PROCEDURE AppendChar(VAR s: ARRAY OF CHAR; ch: CHAR);
    VAR t: ARRAY 2 OF CHAR;
  BEGIN
    t[0] := ch; t[1] := 0X; Append(s, t)
  END AppendChar;

  PROCEDURE AppendInt(VAR s: ARRAY OF CHAR; x: LONGINT);
    VAR digits: ARRAY 24 OF CHAR; i: INTEGER;
  BEGIN
    IF x < 0 THEN AppendChar(s, "-"); x := -x END;
    i := 0;
    REPEAT digits[i] := CHR(ORD("0") + x MOD 10); x := x DIV 10; INC(i) UNTIL x = 0;
    WHILE i > 0 DO DEC(i); AppendChar(s, digits[i]) END
  END AppendInt;


  (* " (Phase 16)" when a type outside the slice comes then, for the
     message saying it cannot be lowered yet (section 1): an array's by its
     element type, a record's by its first field that is outside *)
  PROCEDURE AppendWhen(t: Types.Type; VAR text: ARRAY OF CHAR);
    VAR f: Types.Field; n: INTEGER;
  BEGIN
    IF Types.IsOpenArray(t) OR (t IS Types.PointerType) OR (t IS Types.ProcedureType) THEN
      Append(text, " (Phase 16)")
    ELSIF t IS Types.ArrayType THEN
      AppendWhen(t(Types.ArrayType).elementType, text)
    ELSIF t IS Types.RecordType THEN
      n := 0; WHILE text[n] # 0X DO INC(n) END;
      f := t(Types.RecordType).fields;
      WHILE (f # NIL) & (text[n] = 0X) DO AppendWhen(f.type, text); f := f.next END
    END
  END AppendWhen;

  PROCEDURE Unsupported(line, column: INTEGER; what: ARRAY OF CHAR);
    VAR message: ARRAY 512 OF CHAR;
  BEGIN
    COPY("module ", message);
    Append(message, module.name^);
    Append(message, ": the VAX backend cannot lower this yet: ");
    Append(message, what);
    Diagnostics.Error(line, column, message);
    INC(unsupportedCount)
  END Unsupported;

  (* ---- The body, as a list ---- *)

  PROCEDURE Add(i: Instruction);
  BEGIN
    IF last = NIL THEN first := i ELSE last.next := i END;
    last := i
  END Add;

  PROCEDURE EmitLabel(label: ARRAY OF CHAR);
  BEGIN
    Add(VaxInstructions.Label(label))
  END EmitLabel;

  PROCEDURE EmitComment(text: ARRAY OF CHAR);
  BEGIN
    Add(VaxInstructions.Verbatim(text))
  END EmitComment;

  PROCEDURE NewLabel(VAR label: ARRAY OF CHAR);
  BEGIN
    INC(nextLabel);
    COPY("L_", label); AppendInt(label, nextLabel)
  END NewLabel;

  (* op with its data-type letter and operand count: Op("ADD", "W", "3")
     is "ADDW3" *)
  PROCEDURE Op(base: ARRAY OF CHAR; suffix: CHAR; count: ARRAY OF CHAR; VAR op: ARRAY OF CHAR);
  BEGIN
    COPY(base, op); AppendChar(op, suffix); Append(op, count)
  END Op;

  (* ---- Operands ---- *)

  PROCEDURE Suffix(t: Types.Type): CHAR;
  BEGIN
    RETURN VaxTypes.OperandSuffix(t)
  END Suffix;

  PROCEDURE IsQuad(x: Operand): BOOLEAN;
  BEGIN
    RETURN Suffix(x.type) = "Q"
  END IsQuad;

  PROCEDURE IsReal(t: Types.Type): BOOLEAN;
  BEGIN
    RETURN (t = Types.Real) OR (t = Types.LongReal)
  END IsReal;

  (* Whether t is one of the unsigned integer types, SYSTEM.CARD8..CARD64
     and SYSTEM.CARD (section 20) *)
  PROCEDURE IsCardinal(t: Types.Type): BOOLEAN;
  BEGIN
    RETURN Types.IsCardinal(t)
  END IsCardinal;

  (* The instruction that widens an integer of suffix s to suffix d, by the
     source's family (section 20, proposal 1): MOVZ for a CARD, which is
     zero-extended, CVT for anything else *)
  PROCEDURE Extension(t: Types.Type; s, d: CHAR; VAR op: ARRAY OF CHAR);
  BEGIN
    IF IsCardinal(t) THEN COPY("MOVZ", op) ELSE COPY("CVT", op) END;
    AppendChar(op, s); AppendChar(op, d)
  END Extension;

  (* Whether a value of type t takes two longwords, a pair of registers or
     of slots: a quadword, or a LONGREAL, a G_floating *)
  PROCEDURE IsWide(t: Types.Type): BOOLEAN;
  BEGIN
    RETURN (Suffix(t) = "Q") OR (Suffix(t) = "G")
  END IsWide;

  PROCEDURE NewOperand(kind: INTEGER; t: Types.Type): Operand;
    VAR x: Operand;
  BEGIN
    NEW(x); x.kind := kind; x.type := t; x.value := 0; x.bits := {}; x.bitsHigh := {}; x.realText := NIL;
    x.symbol[0] := 0X; x.outside := FALSE; x.offset := 0; x.slot := -1; x.slots := 0; x.reg := -1;
    x.onAP := FALSE; x.deferred := FALSE; x.baseOp := NIL; x.ownsBase := FALSE;
    x.index := NIL; x.ownsIndex := FALSE;
    x.pinned := FALSE; x.lens := NIL; x.nextLive := NIL;
    RETURN x
  END NewOperand;

  PROCEDURE Immediate(t: Types.Type; value: LONGINT): Operand;
    VAR x: Operand;
  BEGIN
    x := NewOperand(immediate, t); x.value := value;
    RETURN x
  END Immediate;

  (* A REAL or LONGREAL immediate, text its value as MACRO-32 reads it,
     "0.0" for zero *)
  PROCEDURE RealImmediate(t: Types.Type; text: ARRAY OF CHAR): Operand;
    VAR x: Operand;
  BEGIN
    x := NewOperand(immediate, t); x.realText := VaxInstructions.NewText(text);
    RETURN x
  END RealImmediate;

  (* A REAL or LONGREAL immediate of the integer value *)
  PROCEDURE IntegerRealImmediate(t: Types.Type; value: LONGINT): Operand;
    VAR text: ARRAY realTextLength OF CHAR;
  BEGIN
    IF value = 0 THEN COPY("0.0", text) ELSE text[0] := 0X; AppendInt(text, value) END;
    RETURN RealImmediate(t, text)
  END IntegerRealImmediate;

  (* What an expression the backend cannot lower gives, so that generating
     goes on to report what else it cannot: nothing is written *)
  PROCEDURE Dummy(): Operand;
    VAR x: Operand;
  BEGIN
    x := Immediate(Types.Integer, 0); x.standIn := TRUE;
    RETURN x
  END Dummy;

  (* That what, an operation or a comparison, on a and b (b NIL for one
     operand) cannot be lowered yet, naming their types; nothing when one
     is Dummy's, already reported, whose type would mislead *)
  PROCEDURE CannotLower(what: ARRAY OF CHAR; a, b: Operand; line, column: INTEGER);
    VAR text: ARRAY 400 OF CHAR; n: INTEGER;
  BEGIN
    IF a.standIn OR (b # NIL) & b.standIn THEN RETURN END;
    COPY(what, text); Types.Describe(a.type, text);
    IF b # NIL THEN Append(text, " and "); Types.Describe(b.type, text) END;
    n := 0; WHILE text[n] # 0X DO INC(n) END;
    AppendWhen(a.type, text);
    IF (b # NIL) & (text[n] = 0X) THEN AppendWhen(b.type, text) END;
    Unsupported(line, column, text)
  END CannotLower;

  (* The low 32 bits of v *)
  PROCEDURE LongwordBits(v: LONGINT): SET;
    VAR bits: SET; i: INTEGER;
  BEGIN
    bits := {};
    FOR i := 0 TO 31 DO
      IF ODD(v) THEN INCL(bits, i) END;
      v := v DIV 2
    END;
    RETURN bits
  END LongwordBits;

  (* The operand's specifier, or, for a quadword, its low (half 0) or high
     (half 1) longword's *)
  PROCEDURE HalfSpecifier(x: Operand; half: INTEGER): VaxInstructions.Specifier;
    VAR v, hi: LONGINT; spec: VaxInstructions.Specifier; prefix: INTEGER;
  BEGIN
    IF x.kind = immediate THEN
      IF Types.IsSet(x.type) THEN
        IF half = 0 THEN spec := VaxInstructions.Hexadecimal(x.bits)
        ELSE spec := VaxInstructions.Hexadecimal(x.bitsHigh)
        END
      ELSIF x.type = Types.Real THEN spec := VaxInstructions.Real(x.realText^, "F")
      ELSIF x.type = Types.LongReal THEN spec := VaxInstructions.Real(x.realText^, "G")
      ELSIF IsQuad(x) THEN
        (* ASH, not DIV two32: voc's DIV is wrong for a dividend near
           MIN(LONGINT) (vishap-bugs 07), so that the voc-built poc wrote
           ^X7FFFFFFF as the high longword of MIN(HUGEINT) *)
        hi := ASH(x.value, -32);
        IF half = 0 THEN v := x.value - hi * two32
        ELSIF hi < 0 THEN v := hi + two32
        ELSE v := hi
        END;
        spec := VaxInstructions.Hexadecimal(LongwordBits(v))
      ELSIF x.value = -2147483647 - 1 THEN
        spec := VaxInstructions.Hexadecimal(LongwordBits(two31))
      ELSIF IsCardinal(x.type) & (x.value > 2147483647) & (x.value < two32) THEN
        (* a CARD32 above LONGINT's range, by its bits (section 20, proposal 7) *)
        spec := VaxInstructions.Hexadecimal(LongwordBits(x.value))
      ELSE
        spec := VaxInstructions.Decimal(x.value)
      END
    ELSIF x.kind = memory THEN
      IF x.symbol[0] # 0X THEN
        IF x.outside THEN prefix := VaxInstructions.general ELSE prefix := VaxInstructions.noPrefix END;
        spec := VaxInstructions.Relative(x.symbol, x.offset + 4 * half, prefix)
      ELSIF x.baseOp # NIL THEN
        IF x.offset + 4 * half # 0 THEN spec := VaxInstructions.Displacement(x.offset + 4 * half, x.baseOp.reg, FALSE)
        ELSE spec := VaxInstructions.RegisterDeferred(x.baseOp.reg)
        END
      ELSIF x.onAP THEN spec := VaxInstructions.Displacement(x.offset + 4 * half, VaxInstructions.ap, x.deferred)
      ELSE spec := VaxInstructions.Displacement(x.offset + 4 * half, VaxInstructions.fp, x.deferred)
      END;
      IF x.index # NIL THEN spec := VaxInstructions.Indexed(spec, x.index.reg) END
    ELSE
      spec := VaxInstructions.Register(x.reg + half)
    END;
    RETURN spec
  END HalfSpecifier;

  PROCEDURE Specifier(x: Operand): VaxInstructions.Specifier;
  BEGIN
    RETURN HalfSpecifier(x, 0)
  END Specifier;

  PROCEDURE IsImmediateValue(x: Operand; value: LONGINT): BOOLEAN;
  BEGIN
    RETURN (x.kind = immediate) & ~Types.IsSet(x.type) & ~IsReal(x.type) & (x.value = value)
  END IsImmediateValue;

  PROCEDURE IsZero(x: Operand): BOOLEAN;
  BEGIN
    IF x.kind # immediate THEN RETURN FALSE
    ELSIF Types.IsSet(x.type) THEN RETURN (x.bits = {}) & (x.bitsHigh = {})
    ELSIF IsReal(x.type) THEN RETURN x.realText^ = "0.0"
    ELSE RETURN x.value = 0
    END
  END IsZero;

  (* Whether a and b are one location: the same register, variable or slot *)
  PROCEDURE Same(a, b: Operand): BOOLEAN;
  BEGIN
    IF (a = NIL) OR (b = NIL) THEN RETURN FALSE
    ELSIF a = b THEN RETURN TRUE
    ELSIF (a.kind = memory) & (b.kind = memory) THEN
      RETURN (a.symbol = b.symbol) & (a.offset = b.offset) & (a.onAP = b.onAP) & (a.deferred = b.deferred)
        & ((a.baseOp = NIL) & (b.baseOp = NIL) OR (a.baseOp # NIL) & (b.baseOp # NIL) & (a.baseOp.reg = b.baseOp.reg))
        & ((a.index = NIL) & (b.index = NIL) OR (a.index # NIL) & (b.index # NIL) & (a.index.reg = b.index.reg))
    ELSIF (a.kind = register) & (b.kind = register) THEN
      RETURN a.reg = b.reg
    ELSE
      RETURN FALSE
    END
  END Same;


  PROCEDURE Emit1(op: ARRAY OF CHAR; a: Operand);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Operation(op); VaxInstructions.AddSpecifier(l, Specifier(a));
    Add(l)
  END Emit1;

  PROCEDURE Emit2(op: ARRAY OF CHAR; a, b: Operand);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Operation(op);
    VaxInstructions.AddSpecifier(l, Specifier(a)); VaxInstructions.AddSpecifier(l, Specifier(b));
    Add(l)
  END Emit2;

  PROCEDURE Emit3(op: ARRAY OF CHAR; a, b, c: Operand);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Operation(op);
    VaxInstructions.AddSpecifier(l, Specifier(a)); VaxInstructions.AddSpecifier(l, Specifier(b));
    VaxInstructions.AddSpecifier(l, Specifier(c));
    Add(l)
  END Emit3;


  (* op a, label: "BLBC R0, L_3" *)
  PROCEDURE EmitBranch(op: ARRAY OF CHAR; a: Operand; label: ARRAY OF CHAR);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Operation(op);
    VaxInstructions.AddSpecifier(l, Specifier(a));
    VaxInstructions.AddSpecifier(l, VaxInstructions.Relative(label, 0, VaxInstructions.noPrefix));
    Add(l)
  END EmitBranch;

  (* ---- Instructions of operand specifiers ---- *)

  PROCEDURE Reg(n: INTEGER): OperandSpecifier;
  BEGIN
    RETURN VaxInstructions.Register(n)
  END Reg;

  (* #v *)
  PROCEDURE Literal(v: LONGINT): OperandSpecifier;
  BEGIN
    RETURN VaxInstructions.Decimal(v)
  END Literal;

  (* #^X and the eight hexadecimal digits of v's low longword *)
  PROCEDURE HexLiteral(v: LONGINT): OperandSpecifier;
  BEGIN
    RETURN VaxInstructions.Hexadecimal(LongwordBits(v))
  END HexLiteral;

  (* label, a local symbol: relative, or a branch's destination *)
  PROCEDURE LabelRef(label: ARRAY OF CHAR): OperandSpecifier;
  BEGIN
    RETURN VaxInstructions.Relative(label, 0, VaxInstructions.noPrefix)
  END LabelRef;

  (* L^label *)
  PROCEDURE LongRef(label: ARRAY OF CHAR): OperandSpecifier;
  BEGIN
    RETURN VaxInstructions.Relative(label, 0, VaxInstructions.longRelative)
  END LongRef;

  (* G^name, a symbol of another module (section 7) *)
  PROCEDURE ExternalRef(name: ARRAY OF CHAR): OperandSpecifier;
  BEGIN
    RETURN VaxInstructions.Relative(name, 0, VaxInstructions.general)
  END ExternalRef;

  (* (Rn) *)
  PROCEDURE DeferredReg(n: INTEGER): OperandSpecifier;
  BEGIN
    RETURN VaxInstructions.RegisterDeferred(n)
  END DeferredReg;

  (* d(Rn) *)
  PROCEDURE Displaced(d: LONGINT; n: INTEGER): OperandSpecifier;
  BEGIN
    RETURN VaxInstructions.Displacement(d, n, FALSE)
  END Displaced;

  (* The longword whose address is in x, a register or a longword of the
     frame: (Rn) or @d(Rn) *)
  PROCEDURE DeferredThrough(x: Operand): OperandSpecifier;
    VAR spec: OperandSpecifier;
  BEGIN
    spec := Specifier(x);
    IF spec.mode = VaxInstructions.registerMode THEN spec := VaxInstructions.RegisterDeferred(spec.register)
    ELSE spec.mode := VaxInstructions.displacementDeferred
    END;
    RETURN spec
  END DeferredThrough;

  (* -(SP) *)
  PROCEDURE Pushed(): OperandSpecifier;
  BEGIN
    RETURN VaxInstructions.Autodecrement(VaxInstructions.sp)
  END Pushed;

  (* Whether s is the literal #^X00000000 *)
  PROCEDURE IsHexZero(s: OperandSpecifier): BOOLEAN;
  BEGIN
    RETURN (s.mode = VaxInstructions.literal) & (s.form = VaxInstructions.hexadecimal) & (s.bits = {})
      & (s.index = VaxInstructions.noRegister)
  END IsHexZero;

  PROCEDURE Instruction0(op: ARRAY OF CHAR);
  BEGIN
    Add(VaxInstructions.Operation(op))
  END Instruction0;

  PROCEDURE Instruction1(op: ARRAY OF CHAR; a: OperandSpecifier);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Operation(op); VaxInstructions.AddSpecifier(l, a);
    Add(l)
  END Instruction1;

  PROCEDURE Instruction2(op: ARRAY OF CHAR; a, b: OperandSpecifier);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Operation(op); VaxInstructions.AddSpecifier(l, a); VaxInstructions.AddSpecifier(l, b);
    Add(l)
  END Instruction2;

  PROCEDURE Instruction3(op: ARRAY OF CHAR; a, b, c: OperandSpecifier);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Operation(op); VaxInstructions.AddSpecifier(l, a); VaxInstructions.AddSpecifier(l, b);
    VaxInstructions.AddSpecifier(l, c);
    Add(l)
  END Instruction3;

  PROCEDURE Instruction4(op: ARRAY OF CHAR; a, b, c, d: OperandSpecifier);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Operation(op); VaxInstructions.AddSpecifier(l, a); VaxInstructions.AddSpecifier(l, b);
    VaxInstructions.AddSpecifier(l, c); VaxInstructions.AddSpecifier(l, d);
    Add(l)
  END Instruction4;

  PROCEDURE Instruction5(op: ARRAY OF CHAR; a, b, c, d, e: OperandSpecifier);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Operation(op); VaxInstructions.AddSpecifier(l, a); VaxInstructions.AddSpecifier(l, b);
    VaxInstructions.AddSpecifier(l, c); VaxInstructions.AddSpecifier(l, d); VaxInstructions.AddSpecifier(l, e);
    Add(l)
  END Instruction5;

  (* Instructions at the end of the module's lines, outside a procedure *)
  PROCEDURE PutInstruction0(op: ARRAY OF CHAR);
  BEGIN
    AppendOut(VaxInstructions.Operation(op))
  END PutInstruction0;

  PROCEDURE PutInstruction1(op: ARRAY OF CHAR; a: OperandSpecifier);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Operation(op); VaxInstructions.AddSpecifier(l, a);
    AppendOut(l)
  END PutInstruction1;

  PROCEDURE PutInstruction2(op: ARRAY OF CHAR; a, b: OperandSpecifier);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Operation(op); VaxInstructions.AddSpecifier(l, a); VaxInstructions.AddSpecifier(l, b);
    AppendOut(l)
  END PutInstruction2;

  (* A directive at the end of the module's lines, its items given by
     VaxInstructions.AddItem, or the ones here *)
  PROCEDURE PutDirective(op: ARRAY OF CHAR): Instruction;
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Directive(op); AppendOut(l);
    RETURN l
  END PutDirective;

  PROCEDURE PutDirective1(op: ARRAY OF CHAR; a: DirectiveItem);
  BEGIN
    VaxInstructions.AddItem(PutDirective(op), a)
  END PutDirective1;

  PROCEDURE PutDirective2(op: ARRAY OF CHAR; a, b: DirectiveItem);
    VAR l: Instruction;
  BEGIN
    l := PutDirective(op); VaxInstructions.AddItem(l, a); VaxInstructions.AddItem(l, b)
  END PutDirective2;

  (* .PSECT name, then attributes, MACRO's, separated by commas, if any *)
  PROCEDURE Psect(name, attributes: ARRAY OF CHAR);
    VAR l: Instruction; i, j: INTEGER; attribute: ARRAY 16 OF CHAR;
  BEGIN
    l := PutDirective(".PSECT"); VaxInstructions.AddItem(l, VaxInstructions.Keyword(name));
    i := 0;
    WHILE attributes[i] # 0X DO
      j := 0;
      WHILE (attributes[i] # 0X) & (attributes[i] # ",") DO attribute[j] := attributes[i]; INC(i); INC(j) END;
      attribute[j] := 0X;
      VaxInstructions.AddItem(l, VaxInstructions.Keyword(attribute));
      IF attributes[i] = "," THEN INC(i) END
    END
  END Psect;

  (* The label name, global ("name::") or not *)
  PROCEDURE PutSymbolLabel(name: ARRAY OF CHAR; global: BOOLEAN);
  BEGIN
    IF global THEN AppendOut(VaxInstructions.GlobalLabel(name)) ELSE AppendOut(VaxInstructions.Label(name)) END
  END PutSymbolLabel;

  (* A directive in the list being generated, with one item *)
  PROCEDURE EmitDirective1(op: ARRAY OF CHAR; a: DirectiveItem);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Directive(op); VaxInstructions.AddItem(l, a);
    Add(l)
  END EmitDirective1;

  PROCEDURE EmitDirective2(op: ARRAY OF CHAR; a, b: DirectiveItem);
    VAR l: Instruction;
  BEGIN
    l := VaxInstructions.Directive(op); VaxInstructions.AddItem(l, a); VaxInstructions.AddItem(l, b);
    Add(l)
  END EmitDirective2;

  (* ---- Registers and the frame ---- *)

  PROCEDURE Unlive(x: Operand);
    VAR p: Operand;
  BEGIN
    IF live = x THEN live := x.nextLive
    ELSE
      p := live;
      WHILE (p # NIL) & (p.nextLive # x) DO p := p.nextLive END;
      IF p # NIL THEN p.nextLive := x.nextLive END
    END;
    x.nextLive := NIL
  END Unlive;

  (* Gives back what x holds, a register or the frame's slots *)
  PROCEDURE Release(x: Operand);
    VAR i: INTEGER;
  BEGIN
    IF x.kind = register THEN
      INCL(free, x.reg);
      IF IsWide(x.type) THEN INCL(free, x.reg + 1) END;
      Unlive(x); x.kind := immediate
    ELSIF x.kind = memory THEN
      IF x.slot >= 0 THEN
        FOR i := x.slot TO x.slot + x.slots - 1 DO slotUsed[i] := FALSE END;
        x.slot := -1
      END;
      IF x.ownsBase THEN x.ownsBase := FALSE; x.baseOp.pinned := FALSE; Release(x.baseOp) END;
      IF x.ownsIndex THEN x.ownsIndex := FALSE; x.index.pinned := FALSE; Release(x.index) END;
      (* an open array's lengths, which own the block's register once its
         elements are reached through another (IndexOpen) *)
      IF x.lens # NIL THEN Release(x.lens) END
    END
  END Release;

  (* The offset from FP of n slots from slot s, below the locals *)
  PROCEDURE SlotOffset(s, n: INTEGER): LONGINT;
  BEGIN
    RETURN -(localSize + 4 * (s + n))
  END SlotOffset;

  (* Gives back slots s to s + n - 1 *)
  PROCEDURE ReleaseSlots(s, n: INTEGER);
    VAR i: INTEGER;
  BEGIN
    FOR i := s TO s + n - 1 DO slotUsed[i] := FALSE END
  END ReleaseSlots;

  (* n free longwords of the frame, the first of them *)
  PROCEDURE AllocateSlots(n: INTEGER): INTEGER;
    VAR s, i: INTEGER; ok: BOOLEAN;
  BEGIN
    s := 0;
    LOOP
      IF s + n > maxSlots THEN RETURN -1 END;
      ok := TRUE;
      FOR i := s TO s + n - 1 DO IF slotUsed[i] THEN ok := FALSE END END;
      IF ok THEN EXIT END;
      INC(s)
    END;
    FOR i := s TO s + n - 1 DO slotUsed[i] := TRUE END;
    IF s + n > frameSlots THEN frameSlots := s + n END;
    RETURN s
  END AllocateSlots;

  (* Moves the register x to the frame; FALSE if the frame is full *)
  PROCEDURE Spill(x: Operand): BOOLEAN;
    VAR n, s: INTEGER; from: OperandSpecifier; op: ARRAY 8 OF CHAR;
  BEGIN
    IF IsWide(x.type) THEN n := 2 ELSE n := 1 END;
    s := AllocateSlots(n);
    IF s < 0 THEN RETURN FALSE END;
    from := Specifier(x);
    Op("MOV", Suffix(x.type), "", op);
    INCL(free, x.reg);
    IF n = 2 THEN INCL(free, x.reg + 1) END;
    Unlive(x);
    x.kind := memory; x.symbol[0] := 0X; x.offset := SlotOffset(s, n); x.slot := s; x.slots := n; x.reg := -1;
    Instruction2(op, from, Specifier(x));
    RETURN TRUE
  END Spill;

  (* Moves the oldest register in use that is not pinned to the frame;
     FALSE if there is none *)
  PROCEDURE SpillOne(): BOOLEAN;
    VAR x: Operand;
  BEGIN
    x := live;
    WHILE (x # NIL) & x.pinned DO x := x.nextLive END;
    RETURN (x # NIL) & Spill(x)
  END SpillOne;

  (* The first register from Rfrom free for type t - a pair for a
     quadword or a LONGREAL - or -1 *)
  PROCEDURE FreeRegister(t: Types.Type; from: INTEGER): INTEGER;
    VAR r: INTEGER; quad: BOOLEAN;
  BEGIN
    quad := IsWide(t);
    r := from;
    WHILE r <= lastScratch DO
      IF (r IN free) & (~quad OR (r < lastScratch) & (r + 1 IN free)) THEN RETURN r END;
      INC(r)
    END;
    RETURN -1
  END FreeRegister;

  (* A register from Rfrom for a value of type t - a pair for a quadword
     or a LONGREAL - spilling the oldest one in use when none is free *)
  PROCEDURE NewRegisterFrom(t: Types.Type; from, line, column: INTEGER): Operand;
    VAR x, p: Operand; r: INTEGER; quad: BOOLEAN;
  BEGIN
    quad := IsWide(t);
    LOOP
      r := FreeRegister(t, from);
      IF r >= 0 THEN EXIT END;
      IF ~SpillOne() THEN
        Unsupported(line, column, "an expression that needs more registers than R0-R5");
        RETURN Dummy()
      END
    END;
    x := NewOperand(register, t); x.reg := r;
    EXCL(free, r); INCL(used, r);
    IF quad THEN EXCL(free, r + 1); INCL(used, r + 1) END;
    IF live = NIL THEN live := x
    ELSE
      p := live;
      WHILE p.nextLive # NIL DO p := p.nextLive END;
      p.nextLive := x
    END;
    RETURN x
  END NewRegisterFrom;

  PROCEDURE NewRegister(t: Types.Type; line, column: INTEGER): Operand;
  BEGIN
    RETURN NewRegisterFrom(t, firstScratch, line, column)
  END NewRegister;

  (* Before a call: the values in R0 and R1, which a procedure does not
     keep (the design's section 7), moved up to R2-R5, which it does, or
     to the frame *)
  PROCEDURE FreeR0R1(line, column: INTEGER);
    VAR x, next: Operand; r: INTEGER; from: OperandSpecifier; op: ARRAY 8 OF CHAR;
  BEGIN
    x := live;
    WHILE x # NIL DO
      next := x.nextLive;
      IF x.reg <= 1 THEN
        r := FreeRegister(x.type, 2);
        IF r >= 0 THEN
          from := Specifier(x);
          INCL(free, x.reg); IF IsWide(x.type) THEN INCL(free, x.reg + 1) END;
          EXCL(free, r); INCL(used, r); IF IsWide(x.type) THEN EXCL(free, r + 1); INCL(used, r + 1) END;
          x.reg := r;
          Op("MOV", Suffix(x.type), "", op); Instruction2(op, from, Specifier(x))
        ELSIF x.pinned OR ~Spill(x) THEN
          (* a pinned register is an operand's base or index, which a slot
             of the frame cannot be *)
          Unsupported(line, column, "a call while every register and the frame are in use")
        END
      END;
      x := next
    END
  END FreeR0R1;

  (* Register r, free, for a value of type t *)
  PROCEDURE Claim(t: Types.Type; r: INTEGER): Operand;
    VAR x, p: Operand;
  BEGIN
    x := NewOperand(register, t); x.reg := r;
    EXCL(free, r); IF IsWide(x.type) THEN EXCL(free, r + 1) END;
    IF r >= 2 THEN INCL(used, r); IF IsWide(x.type) THEN INCL(used, r + 1) END END;
    IF live = NIL THEN live := x
    ELSE
      p := live;
      WHILE p.nextLive # NIL DO p := p.nextLive END;
      p.nextLive := x
    END;
    RETURN x
  END Claim;

  (* The result of a call, in R0, or R0 and R1 for a quadword or a
     LONGREAL *)
  PROCEDURE CallResult(t: Types.Type): Operand;
  BEGIN
    RETURN Claim(t, 0)
  END CallResult;

  (* A register for type t while a and b (either may be NIL) stay where
     they are *)
  PROCEDURE NewRegisterBeside(t: Types.Type; a, b: Operand; line, column: INTEGER): Operand;
    VAR x: Operand; pa, pb: BOOLEAN;
  BEGIN
    IF a # NIL THEN pa := a.pinned; a.pinned := TRUE END;
    IF b # NIL THEN pb := b.pinned; b.pinned := TRUE END;
    x := NewRegister(t, line, column);
    IF a # NIL THEN a.pinned := pa END;
    IF b # NIL THEN b.pinned := pb END;
    RETURN x
  END NewRegisterBeside;

  (* Every register in use to the frame: before code that only one path
     runs, so that no spill happens on one path only *)
  PROCEDURE SpillAll;
  BEGIN
    WHILE SpillOne() DO END
  END SpillAll;

  (* ---- Moving and widening ---- *)

  (* One longword of a quadword immediate into dst's: CLRL for zero *)
  PROCEDURE MoveHalf(imm, dst: Operand; half: INTEGER);
    VAR from, to: OperandSpecifier;
  BEGIN
    from := HalfSpecifier(imm, half); to := HalfSpecifier(dst, half);
    IF IsHexZero(from) THEN Instruction1("CLRL", to)
    ELSE Instruction2("MOVL", from, to)
    END
  END MoveHalf;

  (* src's value, sign-extended if it is narrower, into dst (whose type
     says how wide); src stays where it is. An integer into a real is
     converted, by CVT, or by MACRO for a constant (#1 is 1.0 to MOVF,
     checked on the development system), a REAL into a LONGREAL by CVTFG, a constant too, as LLVM's
     fpext, so that it keeps a REAL's precision; a LONGREAL into a REAL,
     for SHORT, by CVTGF. A quadword into a real takes poc's runtime
     (AsReal), first. *)
  PROCEDURE MoveInto(src, dst: Operand);
    VAR s, d: CHAR; op: ARRAY 8 OF CHAR; lo, hi: OperandSpecifier;
        imm: Operand;
  BEGIN
    s := Suffix(src.type); d := Suffix(dst.type);
    IF Same(src, dst) THEN
      (* a narrower integer, or a SET, into the quadword it starts (a
         function's result in R0, returned as a LONGINT under -OC): its
         high longword, the sign or 0. A quadword into a real takes
         AsReal first, so never comes here. *)
      IF (d = "Q") & (s # "Q") & ~IsReal(src.type) THEN
        lo := HalfSpecifier(dst, 0); hi := HalfSpecifier(dst, 1);
        IF src.type = Types.Set THEN Instruction1("CLRL", hi)
        ELSE
          IF s # "L" THEN Extension(src.type, s, "L", op); Instruction2(op, lo, lo) END;
          IF IsCardinal(src.type) THEN Instruction1("CLRL", hi)
          ELSE Instruction3("ASHL", Literal(-31), lo, hi)
          END
        END
      ELSIF IsReal(dst.type) & (s # d) & (s # "Q") & ((s = "F") OR ~IsReal(src.type)) THEN
        (* a REAL, or an integer, into the real it starts (a function's
           LONGREAL result in R0): converted in place, CVTFG R0, R0, which
           reads its operand before it writes *)
        COPY("CVT", op); AppendChar(op, s); AppendChar(op, d);
        Emit2(op, src, dst)
      END;
      RETURN
    END;
    IF (src.kind = immediate) & IsReal(src.type) & (s # d) THEN
      COPY("CVT", op); AppendChar(op, s); AppendChar(op, d);
      Emit2(op, src, dst)
    ELSIF src.kind = immediate THEN
      IF IsReal(dst.type) & IsReal(src.type) THEN imm := RealImmediate(dst.type, src.realText^)
      ELSIF IsReal(dst.type) THEN
        imm := IntegerRealImmediate(dst.type, src.value)
      ELSE imm := Immediate(dst.type, src.value); imm.bits := src.bits; imm.bitsHigh := src.bitsHigh
      END;
      IF IsZero(imm) THEN Op("CLR", d, "", op); Emit1(op, dst)
      ELSIF d = "Q" THEN
        MoveHalf(imm, dst, 0); MoveHalf(imm, dst, 1)
      ELSE
        Op("MOV", d, "", op); Emit2(op, imm, dst)
      END
    ELSIF s = d THEN
      Op("MOV", d, "", op); Emit2(op, src, dst)
    ELSIF (d = "Q") & (src.type = Types.Set) THEN (* a SET into a SYSTEM.SET64: zero-extended *)
      lo := HalfSpecifier(dst, 0); hi := HalfSpecifier(dst, 1);
      Instruction2("MOVL", Specifier(src), lo); Instruction1("CLRL", hi)
    ELSIF d = "Q" THEN
      lo := HalfSpecifier(dst, 0); hi := HalfSpecifier(dst, 1);
      IF s = "L" THEN COPY("MOVL", op) ELSE Extension(src.type, s, "L", op) END;
      Instruction2(op, Specifier(src), lo);
      IF IsCardinal(src.type) THEN Instruction1("CLRL", hi)
      ELSE Instruction3("ASHL", Literal(-31), lo, hi)
      END
    ELSIF IsCardinal(src.type) & ~IsReal(dst.type) & (VaxTypes.Size(src.type) < VaxTypes.Size(dst.type)) THEN
      Extension(src.type, s, d, op);
      Emit2(op, src, dst)
    ELSE
      COPY("CVT", op); AppendChar(op, s); AppendChar(op, d);
      Emit2(op, src, dst)
    END
  END MoveInto;

  (* x as a value of the integer type t, at least as wide as x's own *)
  PROCEDURE Widen(x: Operand; t: Types.Type; line, column: INTEGER): Operand;
    VAR r: Operand; op: ARRAY 8 OF CHAR;
  BEGIN
    IF (x.kind = immediate) OR (Suffix(x.type) = Suffix(t)) THEN
      x.type := t; RETURN x
    ELSIF (x.kind = register) & (Suffix(t) # "Q") THEN
      Extension(x.type, Suffix(x.type), Suffix(t), op);
      Emit2(op, x, x);
      x.type := t; RETURN x
    END;
    r := NewRegisterBeside(t, x, NIL, line, column);
    MoveInto(x, r);
    Release(x);
    RETURN r
  END Widen;

  (* x in a register, of its own type *)
  PROCEDURE InRegister(x: Operand; line, column: INTEGER): Operand;
    VAR r: Operand;
  BEGIN
    IF x.kind = register THEN RETURN x END;
    r := NewRegisterBeside(x.type, x, NIL, line, column);
    MoveInto(x, r);
    Release(x);
    RETURN r
  END InRegister;

  (* ---- Expressions ---- *)

  PROCEDURE ^ Expression(e: SyntaxTree.ExprNode; dest: Operand): Operand;

  (* Whether t is a pointer the backend lowers (section 14, items 3 and
     4): to a record or to an array, fixed or open. Only the base's kind is looked at, not its
     contents, which are checked where they are used, so that a record
     reaching itself through its pointers needs no guard. *)
  PROCEDURE IsSlicePointer(t: Types.Type): BOOLEAN;
    VAR base: Types.Type;
  BEGIN
    IF (t = NIL) OR ~(t IS Types.PointerType) THEN RETURN FALSE END;
    base := t(Types.PointerType).base;
    RETURN (base # NIL) & ((base IS Types.ArrayType) OR (base IS Types.RecordType))
  END IsSlicePointer;

  (* Whether t is a procedure type (section 14, item 7): its values are
     the longword address of a procedure's entry mask, NIL 0 *)
  PROCEDURE IsProcedureType(t: Types.Type): BOOLEAN;
  BEGIN
    RETURN (t # NIL) & (t IS Types.ProcedureType) & (t # Types.PredeclaredProcedureType)
  END IsProcedureType;

  PROCEDURE IsSliceScalar(t: Types.Type): BOOLEAN;
  BEGIN
    RETURN (t = Types.Boolean) OR (t = Types.Char) OR (t = Types.Byte) OR (t = Types.Set) OR (t = Types.Set64)
      OR Types.IsInteger(t) & (Suffix(t) # 0X) OR IsReal(t) OR IsSlicePointer(t) OR IsProcedureType(t)
      OR (t = Types.Ptr) (* SYSTEM.PTR: a longword address, never dereferenced *)
  END IsSliceScalar;

  (* Whether t is in the slice (section 1): a scalar above, a fixed array
     of such a type, or a record of such fields *)
  PROCEDURE IsSliceType(t: Types.Type): BOOLEAN;
    VAR f: Types.Field;
  BEGIN
    IF t = NIL THEN RETURN FALSE
    ELSIF IsSliceScalar(t) THEN RETURN TRUE
    ELSIF t IS Types.ArrayType THEN
      RETURN ~t(Types.ArrayType).isOpen & IsSliceType(t(Types.ArrayType).elementType)
    ELSIF t IS Types.RecordType THEN
      f := t(Types.RecordType).fields;
      WHILE f # NIL DO
        IF ~IsSliceType(f.type) THEN RETURN FALSE END;
        f := f.next
      END;
      RETURN TRUE
    END;
    RETURN FALSE
  END IsSliceType;

  (* How many open dimensions t starts with: ARRAY OF ARRAY OF T two,
     ARRAY OF ARRAY 4 OF T one, anything else none *)
  PROCEDURE OpenDims(t: Types.Type): INTEGER;
    VAR n: INTEGER;
  BEGIN
    n := 0;
    WHILE (t # NIL) & (t IS Types.ArrayType) & t(Types.ArrayType).isOpen DO
      INC(n); t := t(Types.ArrayType).elementType
    END;
    RETURN n
  END OpenDims;

  (* t without its open dimensions *)
  PROCEDURE OpenBase(t: Types.Type): Types.Type;
  BEGIN
    WHILE (t # NIL) & (t IS Types.ArrayType) & t(Types.ArrayType).isOpen DO t := t(Types.ArrayType).elementType END;
    RETURN t
  END OpenBase;

  (* Whether a parameter may have type t: one of the slice's, or an open
     array of one (section 14) *)
  PROCEDURE IsParamType(t: Types.Type): BOOLEAN;
  BEGIN
    RETURN IsSliceType(t) OR (OpenDims(t) > 0) & IsSliceType(OpenBase(t))
  END IsParamType;

  (* The length of open dimension dim of x, an open array: a longword in
     memory, dim longwords after x.lens *)
  PROCEDURE LengthOf(x: Operand; dim: INTEGER): Operand;
    VAR n: Operand;
  BEGIN
    n := NewOperand(memory, longword);
    n.symbol := x.lens.symbol; n.outside := x.lens.outside; n.onAP := x.lens.onAP;
    n.baseOp := x.lens.baseOp; n.offset := x.lens.offset + 4 * dim;
    RETURN n
  END LengthOf;

  (* ---- Pointers and type descriptors (section 14, items 3 and 4) ---- *)

  (* How many pointers a value of type t holds: one for a pointer, summed
     through a record's fields and multiplied through a fixed array's
     length, as on LLVM (CountPointerSlots); a procedure value is not
     one *)
  PROCEDURE PointerCount(t: Types.Type): LONGINT;
    VAR count: LONGINT; f: Types.Field; rec: Types.RecordType; arr: Types.ArrayType;
  BEGIN
    IF t = NIL THEN RETURN 0
    ELSIF t IS Types.PointerType THEN RETURN 1
    ELSIF t IS Types.ArrayType THEN
      arr := t(Types.ArrayType);
      IF arr.isOpen THEN RETURN 0 END;
      RETURN arr.length * PointerCount(arr.elementType)
    ELSIF t IS Types.RecordType THEN
      rec := t(Types.RecordType); count := 0;
      IF rec.baseType # NIL THEN count := PointerCount(rec.baseType) END;
      f := rec.fields;
      WHILE f # NIL DO count := count + PointerCount(f.type); f := f.next END;
      RETURN count
    END;
    RETURN 0
  END PointerCount;

  (* Where the elements of a block NEW allocated for arr, an open array,
     start: after its lengths, a longword for each open dimension, rounded
     up to the element's size when it holds pointers, else to its
     alignment, as on LLVM (OpenDataOffset) *)
  PROCEDURE DataOffset(arr: Types.Type): LONGINT;
    VAR elem: Types.Type; header, unit: LONGINT;
  BEGIN
    elem := OpenBase(arr);
    header := 4 * OpenDims(arr);
    IF PointerCount(elem) > 0 THEN unit := VaxTypes.Size(elem) ELSE unit := VaxTypes.Align(elem) END;
    IF unit < 1 THEN unit := 1 END;
    RETURN (header + unit - 1) DIV unit * unit
  END DataOffset;

  (* A descriptor added to the module's list, at its end *)
  PROCEDURE NewDescriptor(rec: Types.RecordType; elem: Types.Type): TypeDescriptor;
    VAR d, p: TypeDescriptor;
  BEGIN
    NEW(d); d.rec := rec; d.elem := elem; d.label[0] := 0X; d.global := FALSE; d.next := NIL;
    IF descriptors = NIL THEN descriptors := d
    ELSE
      p := descriptors;
      WHILE p.next # NIL DO p := p.next END;
      p.next := d
    END;
    RETURN d
  END NewDescriptor;

  (* name, an external symbol, to be declared .EXTERNAL: in the order of
     first use *)
  PROCEDURE AddExternal(name: ARRAY OF CHAR);
    VAR e, p: External;
  BEGIN
    p := NIL; e := externals;
    WHILE (e # NIL) & (e.name # name) DO p := e; e := e.next END;
    IF e = NIL THEN
      NEW(e); COPY(name, e.name); e.next := NIL;
      IF p = NIL THEN externals := e ELSE p.next := e END
    END
  END AddExternal;

  (* The home of obj, a variable or procedure of an imported module, or NIL
     for one of this module's *)
  PROCEDURE HomeOf(obj: SymbolTable.Object): Home;
    VAR h: Home;
  BEGIN
    h := homes;
    WHILE (h # NIL) & (h.obj # obj) DO h := h.next END;
    RETURN h
  END HomeOf;

  (* The object qualifier.name names: name as seen from scope, or, with a
     qualifier, the object of that imported module (step 8). An imported
     variable or procedure poc names by a made-up symbol has its home
     noted, and the first time its full name is entered among the
     module's, so that a symbol it shares with one of this module's is
     reported here (section 5.1, layer 3) *)
  PROCEDURE Resolve(qualifier, name: Names.Name; line, column: INTEGER): SymbolTable.Object;
    VAR m, obj: SymbolTable.Object; h: Home; full, clash: ARRAY 2 * 256 + 2 OF CHAR;
        symbol: VaxTypes.Symbol; text: ARRAY 600 OF CHAR;
  BEGIN
    IF qualifier = NIL THEN RETURN SymbolTable.Find(scope, name) END;
    m := SymbolTable.Find(scope, qualifier);
    IF (m = NIL) OR (m.class # SymbolTable.moduleClass) THEN RETURN NIL END;
    obj := SymbolTable.FindLocal(m.moduleScope, name);
    IF (obj # NIL) & ((obj.class = SymbolTable.varClass) OR (obj.class = SymbolTable.procClass))
       & (obj.externalConvention = NIL)
       & (HomeOf(obj) = NIL) THEN
      NEW(h); h.obj := obj; COPY(m.realModuleName^, h.module); h.next := homes; homes := h;
      COPY(h.module, full); Append(full, "."); Append(full, name^);
      IF ~VaxTypes.Enter(names, full, symbol, clash) THEN
        COPY(full, text); Append(text, " and "); Append(text, clash);
        Append(text, " have the same VAX symbol, "); Append(text, symbol);
        Diagnostics.Error(line, column, text)
      END
    END;
    RETURN obj
  END Resolve;

  (* The symbol of obj, a variable or procedure, as VaxTypes makes it from
     "Module.name", Module its home; an external variable's linkage name,
     verbatim (doc/developer/language-extensions.md, "External variables") *)
  PROCEDURE VariableSymbol(obj: SymbolTable.Object; VAR symbol: VaxTypes.Symbol);
    VAR full: ARRAY 2 * 256 + 2 OF CHAR; h: Home;
  BEGIN
    IF (obj.class = SymbolTable.varClass) & (obj.externalName # NIL) THEN
      Uppercase(obj.externalName^, symbol)
    ELSE
      h := HomeOf(obj);
      IF h = NIL THEN COPY(module.name^, full) ELSE COPY(h.module, full) END;
      Append(full, "."); Append(full, obj.name^);
      VaxTypes.MakeSymbol(full, symbol)
    END
  END VariableSymbol;

  PROCEDURE FindLocal(obj: SymbolTable.Object): Local;
    VAR l: Local;
  BEGIN
    l := locals;
    WHILE (l # NIL) & (l.obj # obj) DO l := l.next END;
    RETURN l
  END FindLocal;

  (* obj, a variable: a module variable by its symbol; a procedure's local
     or copied parameter in the frame, -n(FP); any other parameter n(AP),
     its value, or @n(AP), its address - for a quadword, the address
     moved to a register, n(AP) and n+4(AP) being needed (section 7) *)
  (* obj's static type here: a WITH arm's, when one narrows it *)
  PROCEDURE TypeOf(obj: SymbolTable.Object): Types.Type;
    VAR n: Narrowing;
  BEGIN
    n := narrowings;
    WHILE (n # NIL) & (n.obj # obj) DO n := n.next END;
    IF n # NIL THEN RETURN n.type ELSE RETURN obj.type END
  END TypeOf;

  PROCEDURE Variable(obj: SymbolTable.Object; line, column: INTEGER): Operand;
    VAR x, r: Operand; l: Local;
  BEGIN
    x := NewOperand(memory, TypeOf(obj));
    l := FindLocal(obj);
    IF (l = NIL) & (HomeOf(obj) = NIL) & (obj.externalName = NIL)
       & (SymbolTable.FindLocal(moduleScope, obj.name) # obj) THEN
      (* a procedure's variable this one has no binding for, which the
         nested procedures' analysis should have made a hidden parameter *)
      Unsupported(line, column, "a variable of an enclosing procedure that is not passed here");
      RETURN x
    ELSIF l = NIL THEN
      VariableSymbol(obj, x.symbol);
      IF (HomeOf(obj) # NIL) OR (obj.externalName # NIL) THEN x.outside := TRUE; AddExternal(x.symbol) END
    ELSIF l.where = inFrameAddress THEN
      (* a copied open-array value parameter: its copy's address in the
         frame, its lengths in the argument list *)
      x.offset := l.offset; x.deferred := TRUE
    ELSE
      x.offset := l.offset;
      x.onAP := l.where # inFrame;
      IF l.where = byReference THEN
        x.deferred := TRUE;
        IF IsQuad(x) THEN
          r := NewRegisterFrom(longword, 2, line, column);
          Instruction2("MOVL", Displaced(l.offset, VaxInstructions.ap), Specifier(r));
          r.pinned := TRUE;
          x.onAP := FALSE; x.deferred := FALSE; x.offset := 0; x.baseOp := r; x.ownsBase := TRUE
        END
      END
    END;
    IF (l # NIL) & (l.lenOffset # 0) THEN
      x.lens := NewOperand(memory, longword); x.lens.onAP := TRUE; x.lens.offset := l.lenOffset
    END;
    RETURN x
  END Variable;

  PROCEDURE ^ Trap(code: LONGINT; line, column: INTEGER);

  (* x, a parameter reached by its address, @n(AP), as 0(Rn), its address
     moved to a register: a displacement from it, as a field's or an
     element's, cannot be named on AP *)
  PROCEDURE Rebase(x: Operand; line, column: INTEGER);
    VAR r: Operand; base: INTEGER;
  BEGIN
    r := NewRegister(longword, line, column);
    IF x.onAP THEN base := VaxInstructions.ap ELSE base := VaxInstructions.fp END;
    Instruction2("MOVL", Displaced(x.offset, base), Specifier(r));
    r.pinned := TRUE;
    x.onAP := FALSE; x.deferred := FALSE; x.offset := 0; x.baseOp := r; x.ownsBase := TRUE
  END Rebase;

  (* x moved n bytes on, to a field or an element of type t. A deferred
     x is rebased for a wide t too, at offset 0: a quadword's or a
     G_floating's high longword is 4 bytes past the target of @n(AP),
     which no operand names (until 2026-10-11, @n+4(AP), the next
     argument's target: hash[0] := 25H, hash a VAR ARRAY 8 OF LONGINT,
     under -OC) *)
  PROCEDURE Displace(x: Operand; n: LONGINT; t: Types.Type; line, column: INTEGER);
  BEGIN
    IF x.deferred & ((n # 0) OR IsWide(t)) THEN Rebase(x, line, column) END;
    x.offset := x.offset + n
  END Displace;

  (* The index e of an array of length elements, as a longword in a
     register of its own, pinned, checked first: CMPL Rx, #length-1 and an
     unsigned BLEQU, so that a negative index fails too, over the trap
     (code 2, at e's position); for an open array, whose length lenOp is a
     longword in memory, CMPL Rx, lenOp and BLSSU. A HUGEINT index fails
     unless its high longword is zero. *)
  PROCEDURE CheckedIndex(e: SyntaxTree.ExprNode; length: LONGINT; lenOp: Operand): Operand;
    VAR i, q: Operand; ok, bad: ARRAY 16 OF CHAR;
  BEGIN
    i := Expression(e, NIL);
    NewLabel(ok); bad[0] := 0X;
    IF IsQuad(i) THEN
      q := i; q.pinned := TRUE;
      i := NewRegister(longword, e.line, e.column);
      q.pinned := FALSE;
      NewLabel(bad);
      Instruction1("TSTL", HalfSpecifier(q, 1)); Instruction1("BNEQ", LabelRef(bad));
      Instruction2("MOVL", HalfSpecifier(q, 0), Specifier(i));
      Release(q)
    ELSE
      i := InRegister(Widen(i, longword, e.line, e.column), e.line, e.column)
    END;
    i.type := longword;
    IF lenOp # NIL THEN
      Emit2("CMPL", i, lenOp);
      Instruction1("BLSSU", LabelRef(ok))
    ELSE
      Instruction2("CMPL", Specifier(i), Literal(length - 1));
      Instruction1("BLEQU", LabelRef(ok))
    END;
    IF bad[0] # 0X THEN EmitLabel(bad) END;
    Trap(2, e.line, e.column);
    EmitLabel(ok);
    i.pinned := TRUE;
    RETURN i
  END CheckedIndex;

  (* x, an array, as its element e. A constant index is a displacement.
     Any other is checked (CheckedIndex), then, for an element of 1, 2 or
     4 bytes, the index register of index mode, x[Rx], which scales it by
     the element's size; for any other element - a record, an array or a
     HUGEINT - it is scaled by MULL2 and the element's address made by
     MOVAB x[Rx], Rx, x becoming 0(Rx) (decided with the user 2026-10-06,
     section 8). *)
  PROCEDURE Index(x: Operand; e: SyntaxTree.ExprNode);
    VAR arr: Types.ArrayType; size: LONGINT; v: Types.Value; i, old: Operand; s: CHAR;
  BEGIN
    arr := x.type(Types.ArrayType);
    size := VaxTypes.Size(arr.elementType);
    IF ConstantEvaluator.IsConstantExpr(e, scope) THEN
      v := ConstantEvaluator.Evaluate(e, scope);
      Displace(x, v.intVal * size, arr.elementType, e.line, e.column)
    ELSE
      i := CheckedIndex(e, arr.length, NIL);
      s := Suffix(arr.elementType);
      IF (s = "B") OR (s = "W") OR (s = "L") THEN
        x.index := i; x.ownsIndex := TRUE
      ELSE
        IF size # 1 THEN Instruction2("MULL2", Literal(size), Specifier(i)) END;
        x.index := i;
        Emit2("MOVAB", x, i);
        x.index := NIL;
        IF x.ownsBase THEN old := x.baseOp; old.pinned := FALSE; Release(old) END;
        x.symbol[0] := 0X; x.offset := 0; x.onAP := FALSE; x.deferred := FALSE;
        x.baseOp := i; x.ownsBase := TRUE
      END
    END;
    x.type := arr.elementType
  END Index;

  (* x, an open array, as its element e (section 14): e checked against
     the dimension's length (CheckedIndex), then for an element of 1, 2 or
     4 bytes the index register of index mode, as Index does; for any
     other it is scaled - by the further open dimensions' lengths, at run
     time, and their base's size - and the element's address made by
     MOVAB, x becoming 0(Rx). An element that is an open array itself has
     the next dimension's length first. *)
  PROCEDURE IndexOpen(x: Operand; e: SyntaxTree.ExprNode);
    VAR arr: Types.ArrayType; i, old, lens: Operand; s: CHAR; size: LONGINT; d, dims: INTEGER;
        keep: BOOLEAN;
  BEGIN
    keep := FALSE;
    arr := x.type(Types.ArrayType);
    lens := x.lens;
    i := CheckedIndex(e, 0, LengthOf(x, 0));
    dims := OpenDims(arr.elementType);
    size := VaxTypes.Size(OpenBase(arr.elementType));
    s := Suffix(arr.elementType);
    IF (dims = 0) & ((s = "B") OR (s = "W") OR (s = "L")) THEN
      x.index := i; x.ownsIndex := TRUE
    ELSE
      FOR d := 1 TO dims DO Emit2("MULL2", LengthOf(x, d), i) END;
      IF size # 1 THEN Instruction2("MULL2", Literal(size), Specifier(i)) END;
      x.index := i;
      Emit2("MOVAB", x, i);
      x.index := NIL;
      IF x.ownsBase THEN
        old := x.baseOp;
        (* a block NEW allocated has its lengths where x pointed: the
           register stays, for the next dimensions' lengths *)
        IF (dims > 0) & (lens.baseOp = old) THEN keep := TRUE
        ELSE old.pinned := FALSE; Release(old)
        END
      END;
      x.symbol[0] := 0X; x.outside := FALSE; x.offset := 0; x.onAP := FALSE; x.deferred := FALSE;
      x.baseOp := i; x.ownsBase := TRUE
    END;
    IF dims > 0 THEN
      x.lens := NewOperand(memory, longword);
      x.lens.symbol := lens.symbol; x.lens.outside := lens.outside; x.lens.onAP := lens.onAP;
      x.lens.baseOp := lens.baseOp; x.lens.offset := lens.offset + 4;
      x.lens.ownsBase := lens.ownsBase OR keep; lens.ownsBase := FALSE
    ELSE
      x.lens := NIL;
      IF lens.ownsBase THEN Release(lens) END
    END;
    x.type := arr.elementType
  END IndexOpen;

  (* p^, x being the pointer p (section 14, item 3): p's value in a
     register - the one x is based on when it owns it, so that p.next.next
     is MOVL 4(Rn), Rn - checked for NIL (BNEQ over the trap, code 4, at
     the designator's position), then 0(Rn), of p's base type. A pointer
     to an open array points at its lengths, a longword for each open
     dimension, and its elements are DataOffset bytes on. *)
  PROCEDURE Dereference(x: Operand; line, column: INTEGER): Operand;
    VAR r, y: Operand; base: Types.Type; ok: ARRAY 16 OF CHAR;
  BEGIN
    base := x.type(Types.PointerType).base;
    IF x.kind = register THEN
      r := x; Emit1("TSTL", r)
    ELSIF (x.kind = memory) & x.ownsBase & ~x.ownsIndex & (x.index = NIL) THEN
      r := x.baseOp; x.ownsBase := FALSE;
      Emit2("MOVL", x, r)
    ELSE
      r := NewRegisterBeside(longword, x, NIL, line, column);
      Emit2("MOVL", x, r);
      Release(x)
    END;
    r.type := longword; r.pinned := TRUE;
    NewLabel(ok); Instruction1("BNEQ", LabelRef(ok)); Trap(4, line, column); EmitLabel(ok);
    y := NewOperand(memory, base); y.baseOp := r; y.ownsBase := TRUE;
    IF Types.IsOpenArray(base) THEN
      y.lens := NewOperand(memory, longword); y.lens.baseOp := r;
      y.offset := DataOffset(base)
    END;
    RETURN y
  END Dereference;

  (* t's record: t itself, or a pointer's base; else NIL *)
  PROCEDURE TargetRecord(t: Types.Type): Types.RecordType;
  BEGIN
    IF (t # NIL) & (t IS Types.PointerType) THEN t := t(Types.PointerType).base END;
    IF (t # NIL) & (t IS Types.RecordType) THEN RETURN t(Types.RecordType) END;
    RETURN NIL
  END TargetRecord;

  (* The type qualifier.name names, or NIL *)
  PROCEDURE NamedType(qualifier, name: Names.Name): Types.Type;
    VAR obj: SymbolTable.Object;
  BEGIN
    obj := Resolve(qualifier, name, 0, 0);
    IF (obj # NIL) & (obj.class = SymbolTable.typeClass) THEN RETURN obj.type END;
    RETURN NIL
  END NamedType;

  (* The static type of v(T), v of type t: T for a pointer, T's record for
     a VAR record parameter, as on LLVM *)
  PROCEDURE GuardType(qualifier, name: Names.Name; t: Types.Type): Types.Type;
    VAR g: Types.Type;
  BEGIN
    g := NamedType(qualifier, name);
    IF (t # NIL) & (t IS Types.RecordType) THEN RETURN TargetRecord(g) END;
    RETURN g
  END GuardType;

  (* How many base types rec has: its level among the BaseTypes of its
     descriptor (section 14, item 4) *)
  PROCEDURE ExtensionLevel(rec: Types.RecordType): INTEGER;
    VAR level: INTEGER; r: Types.Type;
  BEGIN
    level := 0; r := rec.baseType;
    WHILE r # NIL DO INC(level); r := r(Types.RecordType).baseType END;
    RETURN level
  END ExtensionLevel;

  (* The hidden tag of obj, a VAR record parameter, n(AP), or NIL *)
  PROCEDURE ParamTag(obj: SymbolTable.Object): Operand;
    VAR l: Local; x: Operand;
  BEGIN
    l := FindLocal(obj);
    IF (l = NIL) OR (l.tagOffset = 0) THEN RETURN NIL END;
    x := NewOperand(memory, longword); x.onAP := TRUE; x.offset := l.tagOffset;
    RETURN x
  END ParamTag;

  (* The tag of the block x points to, the longword before its data: x in
     a register, checked for NIL (trap 4 at line and column, as for a
     dereference: a type test or guard reads the dynamic type, as on LLVM
     and in voc), then -4 from it; x released unless keep, for a guard,
     which leaves x designating the variable *)
  PROCEDURE PointerTag(x: Operand; keep: BOOLEAN; line, column: INTEGER): Operand;
    VAR r, tag: Operand; ok: ARRAY 16 OF CHAR;
  BEGIN
    IF (x.kind = register) & ~keep THEN r := x; Emit1("TSTL", r)
    ELSE
      r := NewRegisterBeside(longword, x, NIL, line, column); Emit2("MOVL", x, r);
      IF ~keep THEN Release(x) END
    END;
    r.type := longword; r.pinned := TRUE;
    NewLabel(ok); Instruction1("BNEQ", LabelRef(ok)); Trap(4, line, column); EmitLabel(ok);
    tag := NewOperand(memory, longword); tag.baseOp := r; tag.ownsBase := TRUE; tag.offset := -4;
    RETURN tag
  END PointerTag;

  PROCEDURE ^ RecordTagRef(rec: Types.RecordType): OperandSpecifier;

  (* tag in a register of its own, pinned, for TagBranches *)
  PROCEDURE TagRegister(tag: Operand; line, column: INTEGER): Operand;
    VAR r: Operand;
  BEGIN
    IF (tag.kind = memory) & tag.ownsBase & ~tag.ownsIndex & (tag.index = NIL) THEN
      r := tag.baseOp; tag.ownsBase := FALSE; Emit2("MOVL", tag, r)
    ELSE
      r := NewRegisterBeside(longword, tag, NIL, line, column); Emit2("MOVL", tag, r); Release(tag)
    END;
    r.type := longword; r.pinned := TRUE;
    RETURN r
  END TagRegister;

  (* Whether the record whose tag is in r (TagRegister) is rec or an
     extension of it, as branches: its descriptor's extension level at
     least rec's, L, and its BaseTypes[L] rec's descriptor, as on LLVM
     (EmitTagTestOnTag); L = 0 needs no level test. A level too low
     branches to isFalse; then, with toTrue, rec's descriptor branches to
     isTrue and another falls through, otherwise another branches to
     isFalse. keep is a register to keep (or NIL). r released *)
  PROCEDURE TagBranches(r: Operand; rec: Types.RecordType; keep: Operand; isFalse, isTrue: ARRAY OF CHAR;
                        toTrue: BOOLEAN; line, column: INTEGER);
    VAR a, m: Operand; level: INTEGER;
  BEGIN
    level := ExtensionLevel(rec);
    m := NewOperand(memory, longword); m.baseOp := r;
    IF level > 0 THEN
      m.offset := 4; Emit2("CMPL", m, Immediate(longword, level)); Instruction1("BLSS", LabelRef(isFalse))
    END;
    a := NewRegisterBeside(longword, r, keep, line, column);
    Instruction2("MOVAB", RecordTagRef(rec), Specifier(a));
    m.offset := 12 + 4 * level; Emit2("CMPL", m, a);
    IF toTrue THEN Instruction1("BEQL", LabelRef(isTrue)) ELSE Instruction1("BNEQ", LabelRef(isFalse)) END;
    Release(a); r.pinned := FALSE; Release(r)
  END TagBranches;

  (* Whether the record whose tag is tag is rec or an extension of it, as
     a BOOLEAN in a register (TagBranches). tag released *)
  PROCEDURE TagTest(tag: Operand; rec: Types.RecordType; line, column: INTEGER): Operand;
    VAR r, f: Operand; done: ARRAY 16 OF CHAR;
  BEGIN
    r := TagRegister(tag, line, column);
    f := NewRegisterBeside(Types.Boolean, r, NIL, line, column); Emit1("CLRB", f);
    NewLabel(done);
    TagBranches(r, rec, f, done, "", FALSE, line, column);
    Instruction2("MOVB", Literal(1), Specifier(f));
    EmitLabel(done);
    RETURN f
  END TagTest;

  (* The guard v(T) on x, v's operand: a pointer's block, or a VAR record
     parameter's hidden tag, tag (NIL for anything else, which the checker
     does not let through), must be a T or an extension of one, else trap
     5 at line and column, as on LLVM; x is left designating v, now of T's
     static type (GuardType) *)
  PROCEDURE Guard(x: Operand; qualifier, name: Names.Name; tag: Operand; line, column: INTEGER);
    VAR t: Types.Type; rec: Types.RecordType; f: Operand; ok: ARRAY 16 OF CHAR;
  BEGIN
    t := GuardType(qualifier, name, x.type); rec := TargetRecord(t);
    IF rec = NIL THEN Unsupported(line, column, "a type guard to this type"); RETURN END;
    IF x.type IS Types.PointerType THEN
      IF tag # NIL THEN Release(tag) END;
      tag := PointerTag(x, TRUE, line, column)
    ELSIF tag = NIL THEN
      Unsupported(line, column, "a type guard on a record that is not a VAR parameter"); RETURN
    END;
    x.pinned := TRUE;
    f := TagTest(tag, rec, line, column);
    x.pinned := FALSE;
    NewLabel(ok); EmitBranch("BLBS", f, ok); Trap(5, line, column); EmitLabel(ok);
    Release(f);
    x.type := t
  END Guard;

  (* Whether e, written v(T), is a type guard rather than a call: v a
     variable, T one type name (LLVM's IsGuardExpr) *)
  PROCEDURE IsGuardCall(e: SyntaxTree.DesignatorExprNode): BOOLEAN;
    VAR obj: SymbolTable.Object; a: SyntaxTree.DesignatorExprNode;
  BEGIN
    IF ~e.hasParens OR (e.args = NIL) OR (e.args.next # NIL) OR ~(e.args IS SyntaxTree.DesignatorExprNode) THEN
      RETURN FALSE
    END;
    a := e.args(SyntaxTree.DesignatorExprNode);
    IF a.hasParens OR (a.designator.selectors # NIL) THEN RETURN FALSE END;
    IF NamedType(a.designator.qualifier, a.designator.name) = NIL THEN RETURN FALSE END;
    obj := Resolve(e.designator.qualifier, e.designator.name, e.line, e.column);
    RETURN (obj # NIL) & (obj.class = SymbolTable.varClass)
  END IsGuardCall;

  (* The type of what d designates, obj with d's selectors applied, without
     generating anything *)
  PROCEDURE StaticType(d: SyntaxTree.Designator; obj: SymbolTable.Object): Types.Type;
    VAR t: Types.Type; sel: SyntaxTree.Selector; e: SyntaxTree.ExprNode; f: Types.Field;
  BEGIN
    t := TypeOf(obj); sel := d.selectors;
    WHILE (sel # NIL) & (t # NIL) DO
      IF (t IS Types.PointerType) & ~(sel IS SyntaxTree.GuardSelector) THEN t := t(Types.PointerType).base END;
      IF sel IS SyntaxTree.FieldSelector THEN
        IF t IS Types.RecordType THEN
          f := Types.FindField(t(Types.RecordType), sel(SyntaxTree.FieldSelector).name);
          IF f = NIL THEN t := NIL ELSE t := f.type END
        ELSE t := NIL
        END
      ELSIF sel IS SyntaxTree.IndexSelector THEN
        e := sel(SyntaxTree.IndexSelector).indices;
        WHILE (e # NIL) & (t # NIL) DO
          IF t IS Types.PointerType THEN t := t(Types.PointerType).base END; (* a[i, j], a[i] a pointer *)
          IF t IS Types.ArrayType THEN t := t(Types.ArrayType).elementType ELSE t := NIL END;
          e := e.next
        END
      ELSIF sel IS SyntaxTree.GuardSelector THEN
        t := GuardType(sel(SyntaxTree.GuardSelector).qualifier, sel(SyntaxTree.GuardSelector).name, t)
      END;
      sel := sel.next
    END;
    RETURN t
  END StaticType;

  PROCEDURE ^ StructuredOperand(v: Types.Value): Operand;

  (* Whether obj is a constant of a record or an array type, which has
     storage in POC_CONST (StructuredOperand) *)
  PROCEDURE IsStructuredConstObject(obj: SymbolTable.Object): BOOLEAN;
  BEGIN
    RETURN (obj # NIL) & (obj.class = SymbolTable.constClass) & (obj.value # NIL)
           & (obj.value.kind = Types.structuredValue)
  END IsStructuredConstObject;

  (* The variable d designates, obj, with its selectors applied: a field is
     its offset from the record (Displace), an element Index's, or
     IndexOpen's for an open array; a pointer is dereferenced, by ^ or
     before a field or an element (Dereference); a type guard checks the
     dynamic type and narrows the static one (Guard). obj may be a
     structured constant, its selectors applied to its storage in
     POC_CONST as to a variable's: a constant index the checker has folded
     already, so a variable one (bug 31); or a string constant, as its
     ARRAY m+1 OF CHAR. *)
  PROCEDURE Locate(d: SyntaxTree.Designator; obj: SymbolTable.Object; line, column: INTEGER): Operand;
    VAR x: Operand; sel: SyntaxTree.Selector; e: SyntaxTree.ExprNode; rec: Types.RecordType; f: Types.Field;
        text: ARRAY 160 OF CHAR; whole: BOOLEAN;
  BEGIN
    IF IsStructuredConstObject(obj) THEN x := StructuredOperand(obj.value)
    ELSIF ConstantEvaluator.IsStringConstant(obj) THEN
      (* indexed: its ARRAY m+1 OF CHAR, a structured constant
         (doc/developer/language-extensions.md, "Indexing a string
         constant") *)
      x := StructuredOperand(ConstantEvaluator.StringArrayValue(obj))
    ELSE x := Variable(obj, line, column)
    END;
    sel := d.selectors; whole := TRUE; (* still obj itself, but for guards *)
    WHILE sel # NIL DO
      IF (x.type IS Types.PointerType) & ~(sel IS SyntaxTree.GuardSelector) THEN
        IF ~IsSlicePointer(x.type) THEN
          COPY("a dereference of a pointer of type ", text); Types.Describe(x.type, text); Append(text, " (Phase 16)");
          Unsupported(sel.line, sel.column, text); RETURN x
        END;
        x := Dereference(x, line, column)
      END;
      IF sel IS SyntaxTree.DereferenceSelector THEN
        (* done above *)
      ELSIF (sel IS SyntaxTree.FieldSelector) & (x.type IS Types.RecordType) THEN
        rec := x.type(Types.RecordType);
        f := Types.FindField(rec, sel(SyntaxTree.FieldSelector).name);
        IF f = NIL THEN RETURN x END;
        Displace(x, VaxTypes.FieldOffset(rec, f), f.type, sel.line, sel.column);
        x.type := f.type
      ELSIF sel IS SyntaxTree.IndexSelector THEN
        e := sel(SyntaxTree.IndexSelector).indices;
        WHILE e # NIL DO
          IF IsSlicePointer(x.type) THEN x := Dereference(x, line, column) END; (* a[i, j], a[i] a pointer *)
          IF ~(x.type IS Types.ArrayType) THEN RETURN x
          ELSIF x.type(Types.ArrayType).isOpen THEN IndexOpen(x, e)
          ELSE Index(x, e)
          END;
          e := e.next
        END
      ELSE
        IF whole THEN Guard(x, sel(SyntaxTree.GuardSelector).qualifier, sel(SyntaxTree.GuardSelector).name, ParamTag(obj), line, column)
        ELSE Guard(x, sel(SyntaxTree.GuardSelector).qualifier, sel(SyntaxTree.GuardSelector).name, NIL, line, column)
        END
      END;
      IF ~(sel IS SyntaxTree.GuardSelector) THEN whole := FALSE END;
      sel := sel.next
    END;
    RETURN x
  END Locate;

  (* x where an instruction can use it as an operand of size bytes: in a
     register when it is in index mode and its own size is not that one,
     since index mode scales by the operand's size in the instruction
     (ASHL's count is a byte, BLBC's operand a longword) *)
  PROCEDURE Fit(x: Operand; size: LONGINT; line, column: INTEGER): Operand;
  BEGIN
    IF (x.kind = memory) & (x.index # NIL) & (VaxTypes.Size(x.type) # size) THEN
      RETURN InRegister(x, line, column)
    END;
    RETURN x
  END Fit;

  (* src's value as a longword into dst, as the calling standard passes
     and returns one (section 7): an integer sign-extended, CHAR and
     BOOLEAN zero-extended *)
  PROCEDURE MoveLong(src, dst: Operand);
    VAR op: ARRAY 8 OF CHAR;
  BEGIN
    dst.type := longword;
    IF (src.kind # immediate) & ((src.type = Types.Char) OR (src.type = Types.Boolean)) THEN
      Emit2("MOVZBL", src, dst)
    ELSIF src.type = Types.Set THEN
      dst.type := Types.Set; MoveInto(src, dst)
    ELSIF Same(src, dst) & (Suffix(src.type) # "L") THEN (* widened in place: CVTWL R0, R0 *)
      COPY("CVT", op); AppendChar(op, Suffix(src.type)); AppendChar(op, "L");
      Emit2(op, src, dst)
    ELSE
      MoveInto(src, dst)
    END
  END MoveLong;

  (* The longword i (0 the count) of an argument list at slots s.. *)
  PROCEDURE ListEntry(s, n, i: INTEGER): Operand;
    VAR x: Operand;
  BEGIN
    x := NewOperand(memory, longword);
    x.offset := SlotOffset(s, n + 1) + 4 * i;
    RETURN x
  END ListEntry;

  (* The symbol of rec's type descriptor, outside if it is another
     module's: a record named at a module's level by the symbol of
     <Module>.<Type> (section 5), its own module's written by
     CollectDescriptors, another module's named in general mode, G^; any
     other record - declared in a procedure, or written inline - by a
     label of this module, L_TD_<n>, its descriptor written because it is
     needed, as on LLVM *)
  PROCEDURE RecordTagSymbol(rec: Types.RecordType; VAR symbol: VaxTypes.Symbol; VAR outside: BOOLEAN);
    VAR full: ARRAY 2 * 256 + 2 OF CHAR; d: TypeDescriptor;
  BEGIN
    outside := FALSE;
    IF rec.name # NIL THEN
      COPY(rec.moduleName^, full); Append(full, "."); Append(full, rec.name^);
      VaxTypes.MakeSymbol(full, symbol);
      IF ~Names.Equals(rec.moduleName, module.name^) THEN AddExternal(symbol); outside := TRUE END
    ELSE
      d := descriptors;
      WHILE (d # NIL) & (d.rec # rec) DO d := d.next END;
      IF d = NIL THEN
        d := NewDescriptor(rec, NIL);
        INC(descriptorCount); COPY("L_TD_", d.label); AppendInt(d.label, descriptorCount)
      END;
      COPY(d.label, symbol)
    END
  END RecordTagSymbol;

  (* rec's descriptor, as an operand: its address *)
  PROCEDURE RecordTagRef(rec: Types.RecordType): OperandSpecifier;
    VAR symbol: VaxTypes.Symbol; outside: BOOLEAN;
  BEGIN
    RecordTagSymbol(rec, symbol, outside);
    IF outside THEN RETURN ExternalRef(symbol) ELSE RETURN LabelRef(symbol) END
  END RecordTagRef;

  (* The symbol of the procedure P bound to owner, a module-level record:
     that of <Module>.<Type>.<P> (section 5), as on LLVM; TRUE, and the
     symbol declared .EXTERNAL, if it is another module's. Every one is
     global, since an importer's descriptors may name it, a hidden one
     included (section 14, item 6). *)
  PROCEDURE MethodSymbol(owner: Types.RecordType; name: ARRAY OF CHAR; VAR symbol: VaxTypes.Symbol): BOOLEAN;
    VAR full: ARRAY 3 * 256 + 3 OF CHAR;
  BEGIN
    COPY(owner.moduleName^, full); Append(full, "."); Append(full, owner.name^); Append(full, ".");
    Append(full, name);
    VaxTypes.MakeSymbol(full, symbol);
    IF Names.Equals(owner.moduleName, module.name^) THEN RETURN FALSE END;
    AddExternal(symbol); RETURN TRUE
  END MethodSymbol;

  (* The operand text of the tag NEW gives an array of elem: empty, for 0,
     when elem holds no pointers; else the label of a descriptor of elem,
     L_AD_<n>, whose size is one element's and whose offsets are of the
     pointers in one, so that the collector (step 4) traces an array of any
     length, as on LLVM (ArrayTagOperand) *)
  PROCEDURE ArrayTag(elem: Types.Type; VAR text: ARRAY OF CHAR);
    VAR d: TypeDescriptor;
  BEGIN
    text[0] := 0X;
    IF PointerCount(elem) = 0 THEN RETURN END;
    d := descriptors;
    WHILE (d # NIL) & ~((d.rec = NIL) & (d.elem = elem)) DO d := d.next END;
    IF d = NIL THEN
      d := NewDescriptor(NIL, elem);
      INC(descriptorCount); COPY("L_AD_", d.label); AppendInt(d.label, descriptorCount)
    END;
    COPY(d.label, text)
  END ArrayTag;

  (* The tag NEW gives an array of elem, as an operand: NIL for 0 *)
  PROCEDURE ArrayTagRef(elem: Types.Type): OperandSpecifier;
    VAR label: ARRAY 64 OF CHAR; spec: OperandSpecifier;
  BEGIN
    ArrayTag(elem, label);
    IF label[0] = 0X THEN spec := NIL ELSE spec := LabelRef(label) END;
    RETURN spec
  END ArrayTagRef;

  (* The symbol a call of obj, a procedure, names: an external one's
     linkage name, verbatim (section 5), else VaxTypes' of "Module.name" *)
  PROCEDURE ProcedureSymbol(obj: SymbolTable.Object; VAR symbol: VaxTypes.Symbol);
  BEGIN
    IF obj.externalConvention # NIL THEN
      IF obj.externalName # NIL THEN Uppercase(obj.externalName^, symbol) ELSE Uppercase(obj.name^, symbol) END
    ELSE
      VariableSymbol(obj, symbol)
    END
  END ProcedureSymbol;

  (* The address of x, a location, into dst: MOVAx, x's size the scale of
     an index (section 8), or MOVL n(AP) for @n(AP) *)
  PROCEDURE AddressOf(x, dst: Operand);
    VAR op: ARRAY 8 OF CHAR;
  BEGIN
    IF x.deferred & (x.index = NIL) THEN
      IF x.onAP THEN Instruction2("MOVL", Displaced(x.offset, VaxInstructions.ap), Specifier(dst))
      ELSE Instruction2("MOVL", Displaced(x.offset, VaxInstructions.fp), Specifier(dst))
      END
    ELSE
      IF (x.index # NIL) & (Suffix(x.type) # 0X) THEN Op("MOVA", Suffix(x.type), "", op) ELSE COPY("MOVAB", op) END;
      Emit2(op, x, dst)
    END
  END AddressOf;

  (* The address of the variable e designates into dst, for a VAR
     argument: MOVAx for a variable, MOVL for a parameter passed by its
     address *)
  PROCEDURE AddressInto(e: SyntaxTree.ExprNode; dst: Operand): BOOLEAN;
    VAR de: SyntaxTree.DesignatorExprNode; obj: SymbolTable.Object; l: Local; x: Operand;
  BEGIN
    IF ~(e IS SyntaxTree.DesignatorExprNode) THEN RETURN FALSE END;
    de := e(SyntaxTree.DesignatorExprNode);
    obj := Resolve(de.designator.qualifier, de.designator.name, e.line, e.column);
    IF (obj = NIL) OR (obj.class # SymbolTable.varClass) THEN RETURN FALSE END;
    l := FindLocal(obj);
    IF IsGuardCall(de) THEN
      x := Locate(de.designator, obj, e.line, e.column);
      Guard(x, de.args(SyntaxTree.DesignatorExprNode).designator.qualifier,
        de.args(SyntaxTree.DesignatorExprNode).designator.name, ParamTag(obj), e.line, e.column);
      AddressOf(x, dst);
      Release(x)
    ELSIF (l # NIL) & (l.where = byReference) & (de.designator.selectors = NIL) THEN
      Instruction2("MOVL", Displaced(l.offset, VaxInstructions.ap), Specifier(dst))
    ELSE
      x := Locate(de.designator, obj, e.line, e.column);
      AddressOf(x, dst);
      Release(x)
    END;
    RETURN TRUE
  END AddressInto;

  (* The string text in POC_CONST, its characters then 0X up to size bytes,
     or to its own end when size is less (section 8): L_STR_<n>, one for
     each text and size, as an ARRAY size OF CHAR *)
  PROCEDURE StringOperand(text: Lexer.Text; size: LONGINT): Operand;
    VAR c, p: StringConstant; n, count: LONGINT; x: Operand;
  BEGIN
    n := 0; WHILE (n < LEN(text^)) & (text[n] # 0X) DO INC(n) END;
    IF size < n + 1 THEN size := n + 1 END;
    p := NIL; c := strings; count := 0;
    WHILE (c # NIL) & ~((c.size = size) & (c.text^ = text^)) DO p := c; c := c.next; INC(count) END;
    IF c = NIL THEN
      NEW(c); c.text := text; c.size := size; c.next := NIL;
      COPY("L_STR_", c.label); AppendInt(c.label, count + 1);
      IF p = NIL THEN strings := c ELSE p.next := c END
    END;
    x := NewOperand(memory, Types.NewArrayType(Types.Char, size, FALSE));
    COPY(c.label, x.symbol);
    RETURN x
  END StringOperand;

  (* The structured constant v in POC_CONST: L_CONST_<n>, one for each
     value, as a variable of v's type there *)
  PROCEDURE StructuredOperand(v: Types.Value): Operand;
    VAR c, p: StructuredConstant; count: LONGINT; x: Operand;
  BEGIN
    p := NIL; c := structureds; count := 0;
    WHILE (c # NIL) & (c.value # v) DO p := c; c := c.next; INC(count) END;
    IF c = NIL THEN
      NEW(c); c.value := v; c.type := v.type; c.next := NIL;
      COPY("L_CONST_", c.label); AppendInt(c.label, count + 1);
      IF p = NIL THEN structureds := c ELSE p.next := c END
    END;
    x := NewOperand(memory, v.type);
    COPY(c.label, x.symbol);
    RETURN x
  END StructuredOperand;

  (* x as a string: a CHAR constant, which a one-character string is
     (Constant), as one of a character *)
  PROCEDURE AsString(x: Operand): Operand;
    VAR text: Lexer.Text;
  BEGIN
    IF (x.kind = immediate) & (x.type = Types.Char) THEN
      NEW(text, 2); text[0] := CHR(x.value); text[1] := 0X;
      RETURN StringOperand(text, 0)
    END;
    RETURN x
  END AsString;

  (* The string constant e, padded to size bytes, or the structured
     constant e (StructuredOperand), as an argument; Dummy, reported, for
     anything else *)
  PROCEDURE StringArgument(e: SyntaxTree.ExprNode; size: LONGINT): Operand;
    VAR v: Types.Value; text: Lexer.Text;
  BEGIN
    v := ConstantEvaluator.Evaluate(e, scope);
    IF v.kind = Types.stringValue THEN RETURN StringOperand(v.stringVal, size)
    ELSIF v.kind = Types.charValue THEN
      NEW(text, 2); text[0] := v.charVal; text[1] := 0X;
      RETURN StringOperand(text, size)
    ELSIF v.kind = Types.structuredValue THEN
      RETURN StructuredOperand(v)
    END;
    Unsupported(e.line, e.column, "a structured constant (Phase 16)");
    RETURN Dummy()
  END StringArgument;

  (* Whether e, a constant expression, is a record's or an array's *)
  PROCEDURE IsStructuredConstant(e: SyntaxTree.ExprNode): BOOLEAN;
    VAR v: Types.Value;
  BEGIN
    v := ConstantEvaluator.Evaluate(e, scope);
    RETURN v.kind = Types.structuredValue
  END IsStructuredConstant;

  PROCEDURE ^ AsReal(x: Operand; t: Types.Type; line, column: INTEGER): Operand;

  (* A call of obj, a procedure of this module, an imported one or an
     external one, the last two in general mode, G^: the arguments
     evaluated left to right into an argument list in the frame, then
     CALLG (decided 2026-10-06, section 7), or CALLS #0 without arguments. A value parameter of a longword or less gets its value, a
     VAR one its variable's address, a HUGEINT or LONGREAL value parameter
     the address of a copy, an array or record one its address, which the callee copies
     from (section 7) - a string's padded to the formal's size, that being
     how much is copied. The result, a function's, in R0 (R0 and R1). *)
  PROCEDURE ^ SystemNew(args: SyntaxTree.ExprNode; line, column: INTEGER);
  PROCEDURE ^ Predeclared(name: ARRAY OF CHAR; qualified: BOOLEAN; args: SyntaxTree.ExprNode; dest: Operand;
                          line, column: INTEGER): Operand;

  (* a, the argument of an open-array parameter of type t, into the
     argument list at slots list.., n longwords, from its i-th: its
     address, then the length of each of t's open dimensions - a fixed
     array's or a string constant's own, an open array's from where it has
     them (section 14). For ARRAY OF SYSTEM.BYTE, whose VAR actual may be
     any variable (Oberon2.pdf, Appendix C), the length is the
     actual's size in bytes, as on LLVM: its type's, or an open array's
     lengths multiplied by its element's size *)
  PROCEDURE OpenArgument(a: SyntaxTree.ExprNode; t: Types.Type; list, n, i: INTEGER);
    VAR v, entry: Operand; at: Types.Type; d, dims: INTEGER;
  BEGIN
    IF ConstantEvaluator.IsConstantExpr(a, scope) THEN v := StringArgument(a, 0)
    ELSE v := Expression(a, NIL)
    END;
    IF v.standIn THEN RETURN END;
    AddressOf(v, ListEntry(list, n, i));
    dims := OpenDims(t); at := v.type;
    IF (dims = 1) & (OpenBase(t) = Types.Byte) THEN
      entry := ListEntry(list, n, i + 1);
      IF OpenDims(at) = 0 THEN
        Instruction2("MOVL", Literal(VaxTypes.Size(at)), Specifier(entry))
      ELSE
        Emit2("MOVL", LengthOf(v, 0), entry);
        FOR d := 1 TO OpenDims(at) - 1 DO Emit2("MULL2", LengthOf(v, d), entry) END;
        IF VaxTypes.Size(OpenBase(at)) # 1 THEN
          Instruction2("MULL2", Literal(VaxTypes.Size(OpenBase(at))), Specifier(entry))
        END
      END;
      Release(v);
      RETURN
    END;
    FOR d := 0 TO dims - 1 DO
      IF (at IS Types.ArrayType) & at(Types.ArrayType).isOpen THEN
        Emit2("MOVL", LengthOf(v, d), ListEntry(list, n, i + 1 + d))
      ELSIF at IS Types.ArrayType THEN
        Instruction2("MOVL", Literal(at(Types.ArrayType).length), Specifier(ListEntry(list, n, i + 1 + d)))
      END;
      IF at IS Types.ArrayType THEN at := at(Types.ArrayType).elementType END
    END;
    Release(v)
  END OpenArgument;

  (* Whether t is an open ARRAY OF CHAR, which a ["VMS"] procedure takes
     by a string descriptor *)
  PROCEDURE IsOpenCharArray(t: Types.Type): BOOLEAN;
  BEGIN
    RETURN (OpenDims(t) = 1) & (OpenBase(t) = Types.Char)
  END IsOpenCharArray;

  (* Frame slots for a value of type t, which stay until released: a
     temporary the callee reads; NIL, reported, if the frame is full *)
  PROCEDURE FrameTemporary(t: Types.Type; line, column: INTEGER): Operand;
    VAR x: Operand; n: INTEGER;
  BEGIN
    n := SHORT((VaxTypes.Size(t) + 3) DIV 4);
    x := NewOperand(memory, t); x.slot := AllocateSlots(n);
    IF x.slot < 0 THEN Unsupported(line, column, "a call when the frame is full"); RETURN NIL END;
    x.slots := n; x.offset := SlotOffset(x.slot, n);
    RETURN x
  END FrameTemporary;

  (* a, the argument of an open ARRAY OF CHAR parameter p of a ["VMS"]
     procedure, as a CLASS_S string descriptor built in the frame, its
     address into entry (doc/developer/vms-sdl-interfaces.md, part 1,
     proposal 2; Introduction to VMS System Routines, 2.9.2): the length,
     a word; DSC$K_DTYPE_T, 14, and DSC$K_CLASS_S, 1, a byte each; the
     address. A constant string is described at its own length; a VAR
     parameter's actual, VMS's output, at LEN(a); any other's up to its
     first 0X, found by LOCC, or at LEN(a) if it has none. A length over
     65,535 is cut to that. The descriptor is returned, to be released
     after the call. *)
  PROCEDURE StringDescriptor(a: SyntaxTree.ExprNode; p: Types.Param; entry: Operand): Operand;
    VAR desc, length, kind, address, v: Operand; c: Types.Value; n: LONGINT;
        label: ARRAY 16 OF CHAR; constant: BOOLEAN;
  BEGIN
    desc := FrameTemporary(Types.Int64, a.line, a.column); (* two slots *)
    IF desc = NIL THEN RETURN NIL END;
    desc.type := Types.Int16; (* its length *)
    length := NewOperand(memory, longword); length.offset := desc.offset;
    kind := NewOperand(memory, Types.Int16); kind.offset := desc.offset + 2;
    address := NewOperand(memory, longword); address.offset := desc.offset + 4;
    constant := ConstantEvaluator.IsConstantExpr(a, scope);
    IF constant THEN
      c := ConstantEvaluator.Evaluate(a, scope);
      constant := (c.kind = Types.stringValue) OR (c.kind = Types.charValue)
    END;
    IF constant THEN
      v := StringArgument(a, 0);
      n := v.type(Types.ArrayType).length - 1 (* without its 0X *)
    ELSE
      v := Expression(a, NIL);
      IF v.standIn THEN RETURN desc END;
      IF (v.type IS Types.ArrayType) & ~v.type(Types.ArrayType).isOpen THEN n := v.type(Types.ArrayType).length
      ELSE n := -1
      END
    END;
    IF n >= 0 THEN
      IF n > 65535 THEN n := 65535 END;
      Instruction2("MOVW", Literal(n), Specifier(desc))
    ELSE
      (* an open array's length, its high word overwritten next *)
      Emit2("MOVL", LengthOf(v, 0), length);
      Emit2("CMPL", length, Immediate(longword, 65535));
      NewLabel(label); Instruction1("BLEQU", LabelRef(label));
      Instruction2("MOVW", Literal(65535), Specifier(desc));
      EmitLabel(label)
    END;
    Instruction2("MOVW", VaxInstructions.HexadecimalDigits(LongwordBits(010EH), 4), Specifier(kind)); (* DSC$K_CLASS_S, 1, and DSC$K_DTYPE_T, 14 *)
    AddressOf(v, address);
    Release(v);
    IF ~constant & ~p.isVar THEN
      (* up to the first 0X: LOCC leaves in R0 the bytes from it to the end,
         0 if there is none *)
      FreeR0R1(a.line, a.column);
      Instruction3("LOCC", Literal(0), Specifier(desc), DeferredThrough(address));
      Instruction2("SUBW2", Reg(0), Specifier(desc))
    END;
    Emit2("MOVAQ", desc, entry);
    RETURN desc
  END StringDescriptor;

  (* Whether e is a string, a character or a structured constant, which
     StringArgument puts in POC_CONST *)
  PROCEDURE IsTextOrStructuredConstant(e: SyntaxTree.ExprNode): BOOLEAN;
    VAR v: Types.Value;
  BEGIN
    IF ~ConstantEvaluator.IsConstantExpr(e, scope) THEN RETURN FALSE END;
    v := ConstantEvaluator.Evaluate(e, scope);
    RETURN (v.kind = Types.stringValue) OR (v.kind = Types.charValue)
      OR (v.kind = Types.structuredValue)
  END IsTextOrStructuredConstant;

  (* a, the argument of a parameter p of a ["VMS"] procedure that it takes
     by reference or by descriptor, into entry, its longword of the
     argument list (doc/developer/vms-sdl-interfaces.md, part 1): NIL a 0,
     VMS's omitted argument; an open ARRAY OF CHAR a string descriptor
     (StringDescriptor); a VAR parameter its variable's address; a
     read-only one, x-, its actual's address - of an open array, element
     0's, with no lengths, and of a value an x- ARRAY OF SYSTEM.BYTE takes
     (part 2, proposal 7), a copy's in the frame - a scalar's copied to
     the frame unless it is a variable of the formal's own type. What it leaves in the frame is
     returned, to be released after the call; NIL when nothing is. *)
  PROCEDURE VmsArgument(a: SyntaxTree.ExprNode; p: Types.Param; entry: Operand): Operand;
    VAR v, temp: Operand;
  BEGIN
    temp := NIL;
    IF a IS SyntaxTree.NilExprNode THEN Emit1("CLRL", entry)
    ELSIF IsOpenCharArray(p.type) THEN temp := StringDescriptor(a, p, entry)
    ELSIF p.isVar THEN
      IF ~AddressInto(a, entry) THEN Unsupported(a.line, a.column, "this VAR argument") END
    ELSIF (OpenDims(p.type) > 0) OR ~IsSliceScalar(p.type) THEN
      IF IsTextOrStructuredConstant(a) THEN
        IF OpenDims(p.type) > 0 THEN v := StringArgument(a, 0)
        ELSE v := StringArgument(a, VaxTypes.Size(p.type))
        END
      ELSE v := Expression(a, NIL)
      END;
      IF (v.kind = memory) & ~v.standIn THEN
        AddressOf(v, entry);
        IF v.slot >= 0 THEN temp := v ELSE Release(v) END
      ELSE
        (* a value, which an x- ARRAY OF SYSTEM.BYTE takes (part 2,
           proposal 7): its address is a copy's in the frame *)
        temp := FrameTemporary(v.type, a.line, a.column);
        IF temp # NIL THEN MoveInto(v, temp); Release(v); AddressOf(temp, entry) END
      END
    ELSIF IsProcedureType(p.type) THEN
      temp := FrameTemporary(p.type, a.line, a.column);
      IF temp # NIL THEN
        v := Expression(a, temp); (* a procedure, MOVAB to the temporary *)
        MoveLong(v, temp); Release(v); temp.type := p.type;
        AddressOf(temp, entry)
      END
    ELSE
      v := Expression(a, NIL);
      IF (v.kind = memory) & (v.type = p.type) & ~v.standIn THEN
        AddressOf(v, entry);
        (* a value spilled to the frame stays there until the call *)
        IF v.slot >= 0 THEN temp := v ELSE Release(v) END
      ELSE
        temp := FrameTemporary(p.type, a.line, a.column);
        IF temp # NIL THEN
          IF IsReal(p.type) & (IsQuad(v) OR IsCardinal(v.type)) THEN v := AsReal(v, p.type, a.line, a.column) END;
          MoveInto(v, temp); Release(v);
          AddressOf(temp, entry)
        END
      END
    END;
    RETURN temp
  END VmsArgument;

  (* Whether p, a parameter of a procedure, takes its actual's type tag as
     a hidden longword after the address: a VAR record parameter of an
     Oberon procedure (section 14, item 5), as on LLVM (NeedsHiddenTag),
     but not of an external one, which takes the address alone *)
  PROCEDURE HasTag(p: Types.Param; external: BOOLEAN): BOOLEAN;
  BEGIN
    RETURN ~external & p.isVar & (p.type # NIL) & (p.type IS Types.RecordType)
  END HasTag;

  (* The tag of a, a VAR record argument whose address is already in addr,
     into dst: the hidden one of a VAR record parameter passed on as it
     is; a heap block's, the longword before the record, when a ends in
     ^; else the descriptor of a's static type, or 0 for an unnamed record
     of another module, which has none this module can name (LLVM's
     EmitDynamicTag) *)
  PROCEDURE ArgumentTag(a: SyntaxTree.ExprNode; addr, dst: Operand);
    VAR de: SyntaxTree.DesignatorExprNode; obj: SymbolTable.Object; l: Local; sel: SyntaxTree.Selector;
        t: Types.Type; rec: Types.RecordType;
  BEGIN
    de := a(SyntaxTree.DesignatorExprNode);
    obj := Resolve(de.designator.qualifier, de.designator.name, a.line, a.column);
    IF obj = NIL THEN RETURN END;
    l := FindLocal(obj);
    sel := de.designator.selectors;
    WHILE (sel # NIL) & (sel.next # NIL) DO sel := sel.next END;
    IF (sel = NIL) & (l # NIL) & (l.tagOffset # 0) THEN
      Instruction2("MOVL", Displaced(l.tagOffset, VaxInstructions.ap), Specifier(dst))
    ELSIF (sel # NIL) & (sel IS SyntaxTree.DereferenceSelector) THEN
      Emit3("SUBL3", Immediate(Types.LongInt, 4), addr, dst);
      Instruction2("MOVL", DeferredThrough(dst), Specifier(dst))
    ELSE
      t := StaticType(de.designator, obj);
      IF (t # NIL) & (t IS Types.RecordType) THEN
        rec := t(Types.RecordType);
        IF (rec.name = NIL) & (rec.moduleName # NIL) & ~Names.Equals(rec.moduleName, module.name^) THEN
          Emit1("CLRL", dst)
        ELSE
          Instruction2("MOVAB", RecordTagRef(rec), Specifier(dst))
        END
      END
    END
  END ArgumentTag;

  (* d's selectors cut before stop, and put back: prev is the one before
     stop, NIL when stop is the first *)
  PROCEDURE CutSelectors(d: SyntaxTree.Designator; stop: SyntaxTree.Selector; VAR prev: SyntaxTree.Selector);
  BEGIN
    IF d.selectors = stop THEN prev := NIL; d.selectors := NIL
    ELSE
      prev := d.selectors;
      WHILE prev.next # stop DO prev := prev.next END;
      prev.next := NIL
    END
  END CutSelectors;

  PROCEDURE RestoreSelectors(d: SyntaxTree.Designator; stop, prev: SyntaxTree.Selector);
  BEGIN
    IF prev = NIL THEN d.selectors := stop ELSE prev.next := stop END
  END RestoreSelectors;

  (* Whether d, obj and its selectors, called, is a type-bound procedure,
     v.P or v.P^, rather than a procedure-typed field; if so, what to call
     and how, as on LLVM (FindMethodTarget, GenerateMethodCall): a
     receiver whose dynamic type is known exactly, a record variable, field
     or element, calls the procedure its static type's ProcTab holds
     directly, as does v.P^, the base type's; any other goes through the
     ProcTab of its tag. A procedure with a pointer receiver needs a block
     behind the receiver; anything else is refused, as on LLVM. *)
  PROCEDURE MethodCallTarget(d: SyntaxTree.Designator; obj: SymbolTable.Object; line, column: INTEGER): MethodTarget;
    VAR sel, last, beforeLast, prev, real: SyntaxTree.Selector; t: Types.Type; rec, base: Types.RecordType;
        m: MethodTarget; name: Names.Name; method: Types.Method; baseCall: BOOLEAN;
  BEGIN
    sel := d.selectors; last := NIL; beforeLast := NIL;
    WHILE sel # NIL DO beforeLast := last; last := sel; sel := sel.next END;
    IF last = NIL THEN RETURN NIL END;
    NEW(m); m.d := d; m.obj := obj; baseCall := FALSE;
    IF last IS SyntaxTree.FieldSelector THEN m.stop := last
    ELSIF (last IS SyntaxTree.DereferenceSelector) & (beforeLast # NIL) & (beforeLast IS SyntaxTree.FieldSelector) THEN
      m.stop := beforeLast; baseCall := TRUE
    ELSE RETURN NIL
    END;
    name := m.stop(SyntaxTree.FieldSelector).name;
    CutSelectors(d, m.stop, prev);
    t := StaticType(d, obj);
    (* the last selector of the receiver but a guard, which keeps where the
       dynamic type comes from *)
    real := NIL; sel := d.selectors;
    WHILE sel # NIL DO
      IF ~(sel IS SyntaxTree.GuardSelector) THEN real := sel END;
      sel := sel.next
    END;
    RestoreSelectors(d, m.stop, prev);
    m.pointer := (t # NIL) & (t IS Types.PointerType);
    rec := TargetRecord(t);
    IF (rec = NIL) OR (Types.FindField(rec, name) # NIL) THEN RETURN NIL END;
    method := Types.FindMethod(rec, name);
    IF method = NIL THEN RETURN NIL END;
    m.rec := rec;
    m.fromBlock := m.pointer OR (real # NIL) & (real IS SyntaxTree.DereferenceSelector);
    m.fromParam := ~m.fromBlock & (real = NIL) & (ParamTag(obj) # NIL);
    IF baseCall THEN
      m.called := NIL;
      IF rec.baseType # NIL THEN
        base := rec.baseType(Types.RecordType);
        m.called := Types.FindMethod(base, name);
        IF m.called # NIL THEN m.owner := Types.MethodOwner(base, m.called) END
      END;
      IF m.called = NIL THEN Unsupported(line, column, "a base-type call with no base procedure"); RETURN m END
    ELSE
      m.slot := MethodSlots.SlotOfMethod(rec, method);
      IF m.slot < 0 THEN Unsupported(line, column, "a type-bound procedure with no ProcTab slot"); RETURN m END;
      IF m.fromBlock OR m.fromParam THEN m.indirect := TRUE; m.called := method
      ELSE m.called := MethodSlots.SlotMethod(rec, m.slot, m.owner)
      END
    END;
    IF ~m.called.receiverIsVar & ~m.fromBlock THEN
      Unsupported(line, column, "a pointer receiver given a record that is not a heap block")
    END;
    RETURN m
  END MethodCallTarget;

  (* The receiver of m into entry, its first argument: a pointer, checked
     for NIL (trap 4 at line and column), or a record's address; then,
     for a VAR receiver, its tag into tagEntry: a VAR record parameter's
     own, the block's, the longword before it, or the static type's
     descriptor *)
  PROCEDURE ReceiverInto(m: MethodTarget; entry, tagEntry: Operand; line, column: INTEGER);
    VAR prev: SyntaxTree.Selector; x, r: Operand; ok: ARRAY 16 OF CHAR;
  BEGIN
    CutSelectors(m.d, m.stop, prev);
    x := Locate(m.d, m.obj, line, column);
    RestoreSelectors(m.d, m.stop, prev);
    IF x.standIn THEN RETURN END;
    IF m.pointer THEN
      r := NewRegisterBeside(longword, x, NIL, line, column); Emit2("MOVL", x, r); Release(x);
      NewLabel(ok); Instruction1("BNEQ", LabelRef(ok)); Trap(4, line, column); EmitLabel(ok);
      Emit2("MOVL", r, entry);
      IF m.called.receiverIsVar THEN
        x := NewOperand(memory, longword); x.baseOp := r; x.ownsBase := TRUE; x.offset := -4;
        Emit2("MOVL", x, tagEntry); Release(x)
      ELSE Release(r)
      END
    ELSE
      AddressOf(x, entry); Release(x);
      IF m.called.receiverIsVar THEN
        IF m.fromParam THEN Emit2("MOVL", ParamTag(m.obj), tagEntry)
        ELSIF m.fromBlock THEN
          Emit3("SUBL3", Immediate(Types.LongInt, 4), entry, tagEntry);
          Instruction2("MOVL", DeferredThrough(tagEntry), Specifier(tagEntry))
        ELSE Instruction2("MOVAB", RecordTagRef(m.rec), Specifier(tagEntry))
        END
      END
    END
  END ReceiverInto;

  (* Whether a nested procedure's hidden arguments for obj, a variable it
     needs, include its type tag: a VAR record parameter's, a VAR receiver's
     too, as on LLVM (NeedHasTag) *)
  PROCEDURE NeedHasTag(obj: SymbolTable.Object): BOOLEAN;
  BEGIN
    RETURN obj.isVarParam & (obj.type # NIL) & (obj.type IS Types.RecordType)
  END NeedHasTag;

  (* The symbol of np, a nested procedure, entered when its root was *)
  PROCEDURE NestedSymbol(np: NestedProcedures.NestedProc; VAR symbol: VaxTypes.Symbol);
    VAR s: NestedSym;
  BEGIN
    s := nestedSyms;
    WHILE (s # NIL) & (s.np # np) DO s := s.next END;
    IF s # NIL THEN symbol := s.symbol ELSE symbol[0] := 0X END
  END NestedSymbol;

  (* The procedure a call calls: through a value, (Rn) when callee is in a
     register, @n(FP) when it was spilled; else symbol, G^ when outside *)
  PROCEDURE CalledRef(callee: Operand; symbol: ARRAY OF CHAR; outside: BOOLEAN): OperandSpecifier;
    VAR spec: OperandSpecifier;
  BEGIN
    IF callee # NIL THEN spec := DeferredThrough(callee)
    ELSIF outside THEN spec := ExternalRef(symbol)
    ELSE spec := LabelRef(symbol)
    END;
    RETURN spec
  END CalledRef;

  PROCEDURE Call(d: SyntaxTree.Designator; args: SyntaxTree.ExprNode; line, column: INTEGER): Operand;
    CONST maxCopies = 16;
    VAR obj: SymbolTable.Object; pt: Types.ProcedureType; p: Types.Param; a: SyntaxTree.ExprNode;
        v, entry, callee: Operand; copy: ARRAY maxCopies OF Operand; n, i, list, copies, first: INTEGER;
        symbol: VaxTypes.Symbol; text: ARRAY 160 OF CHAR; external, outside: BOOLEAN;
        m: MethodTarget; ok: ARRAY 24 OF CHAR; t: Types.Type;
        nested: NestedProcedures.NestedProc; need: NestedProcedures.Need; dim: INTEGER;
  BEGIN
    obj := Resolve(d.qualifier, d.name, line, column);
    IF obj = NIL THEN RETURN NIL END;
    m := NIL; callee := NIL; t := NIL;
    IF (obj.class = SymbolTable.varClass) & (d.selectors # NIL) THEN
      m := MethodCallTarget(d, obj, line, column);
      IF (m # NIL) & (m.called = NIL) THEN RETURN NIL END
    END;
    IF m # NIL THEN
      pt := m.called.procType
    ELSIF (obj.type = Types.PredeclaredProcedureType) & (d.qualifier # NIL) & Names.Equals(d.name, "NEW") THEN
      SystemNew(args, line, column); RETURN NIL
    ELSIF obj.type = Types.PredeclaredProcedureType THEN
      RETURN Predeclared(d.name^, d.qualifier # NIL, args, NIL, line, column)
    ELSIF obj.class = SymbolTable.varClass THEN
      (* through a procedure value: a variable, a parameter, a field or an
         element of procedure type *)
      t := StaticType(d, obj);
      IF ~IsProcedureType(t) THEN Unsupported(line, column, "a call of this designator"); RETURN NIL END;
      pt := t(Types.ProcedureType)
    ELSIF obj.class # SymbolTable.procClass THEN
      Unsupported(line, column, "a call of this designator"); RETURN NIL
    ELSIF d.selectors # NIL THEN
      Unsupported(line, column, "a call through a selector (Phase 16)"); RETURN NIL
    ELSE
      pt := obj.type(Types.ProcedureType)
    END;
    (* a procedure nested in the one being generated, which takes hidden
       arguments after its own (section 14, item 8) *)
    nested := NIL;
    IF (m = NIL) & (obj.class = SymbolTable.procClass) & (nestedRoot # NIL) THEN
      nested := NestedProcedures.Find(nestedRoot, obj)
    END;
    external := (m = NIL) & (obj.externalConvention # NIL);
    IF (pt.resultType # NIL) & ~IsSliceScalar(pt.resultType) THEN
      COPY("a call returning ", text); Types.Describe(pt.resultType, text); AppendWhen(pt.resultType, text);
      Unsupported(line, column, text); RETURN NIL
    END;
    (* the receiver first: a pointer or an address, and a VAR receiver's tag *)
    first := 0;
    IF m # NIL THEN first := 1; IF m.called.receiverIsVar THEN first := 2 END END;
    n := first; copies := 0; p := pt.params;
    WHILE p # NIL DO
      IF ~IsParamType(p.type) THEN
        COPY("a parameter of type ", text); Types.Describe(p.type, text); AppendWhen(p.type, text);
        Unsupported(line, column, text); RETURN NIL
      END;
      IF external THEN
        (* one longword each; a descriptor or a read-only argument may take
           the frame (VmsArgument) *)
        IF p.isReadOnly OR (OpenDims(p.type) > 0) THEN INC(copies) END;
        INC(n)
      ELSE
        IF ~p.isVar & IsWide(p.type) THEN INC(copies) END;
        INC(n, 1 + OpenDims(p.type))
      END;
      IF HasTag(p, external) THEN INC(n) END;
      p := p.next
    END;
    IF nested # NIL THEN
      need := nested.needs;
      WHILE need # NIL DO
        INC(n, 1 + OpenDims(need.obj.type));
        IF NeedHasTag(need.obj) THEN INC(n) END;
        need := need.next
      END
    END;
    IF copies > maxCopies THEN Unsupported(line, column, "a call with this many arguments copied to the frame"); RETURN NIL END;
    IF t # NIL THEN
      (* the procedure value first, as on LLVM, checked for NIL (trap 4
         at the designator); in R2-R5, which the call does not need to
         move, or the frame if it is spilled *)
      outside := FALSE;
      v := Locate(d, obj, line, column);
      callee := NewRegisterFrom(t, 2, line, column);
      MoveInto(v, callee); Release(v);
      NewLabel(ok); Instruction1("BNEQ", LabelRef(ok)); Trap(4, line, column); EmitLabel(ok)
    ELSIF m # NIL THEN
      outside := ~m.indirect & MethodSymbol(m.owner, m.called.name^, symbol)
    ELSIF nested # NIL THEN
      NestedSymbol(nested, symbol); outside := FALSE
    ELSE
      ProcedureSymbol(obj, symbol);
      outside := external OR (HomeOf(obj) # NIL); (* an imported procedure's is another module's too *)
      IF outside THEN AddExternal(symbol) END
    END;
    IF n = 0 THEN
      FreeR0R1(line, column);
      Instruction2("CALLS", Literal(0), CalledRef(callee, symbol, outside))
    ELSE
      list := AllocateSlots(n + 1);
      IF list < 0 THEN Unsupported(line, column, "a call when the frame is full"); RETURN NIL END;
      Instruction2("MOVL", Literal(n), Specifier(ListEntry(list, n, 0)));
      IF m # NIL THEN
        IF first = 2 THEN ReceiverInto(m, ListEntry(list, n, 1), ListEntry(list, n, 2), line, column)
        ELSE ReceiverInto(m, ListEntry(list, n, 1), NIL, line, column)
        END
      END;
      p := pt.params; a := args; i := 1 + first; copies := 0;
      WHILE p # NIL DO
        entry := ListEntry(list, n, i);
        IF external & (p.isVar OR p.isReadOnly OR (OpenDims(p.type) > 0)) THEN
          copy[copies] := VmsArgument(a, p, entry);
          IF copy[copies] # NIL THEN INC(copies) END
        ELSIF OpenDims(p.type) > 0 THEN
          OpenArgument(a, p.type, list, n, i);
          INC(i, OpenDims(p.type))
        ELSIF p.isVar THEN
          IF ~AddressInto(a, entry) THEN Unsupported(a.line, a.column, "this VAR argument")
          ELSIF HasTag(p, external) THEN
            ArgumentTag(a, entry, ListEntry(list, n, i + 1)); INC(i)
          END
        ELSIF ~IsSliceScalar(p.type) THEN
          IF ConstantEvaluator.IsConstantExpr(a, scope) THEN v := StringArgument(a, VaxTypes.Size(p.type))
          ELSE v := Expression(a, NIL)
          END;
          AddressOf(v, entry); Release(v)
        ELSE
          IF IsProcedureType(p.type) THEN v := Expression(a, entry) (* a procedure, MOVAB to the list *)
          ELSE v := Expression(a, NIL)
          END;
          IF IsReal(p.type) & (IsQuad(v) OR IsCardinal(v.type)) THEN v := AsReal(v, p.type, a.line, a.column) END;
          IF IsWide(p.type) THEN
            (* the address of a copy in the frame, kept until the call
               returns: the callee copies it again, or reads it if it is
               read-only (section 7) *)
            copy[copies] := NewOperand(memory, p.type);
            copy[copies].slot := AllocateSlots(2); copy[copies].slots := 2;
            copy[copies].offset := SlotOffset(copy[copies].slot, 2);
            MoveInto(v, copy[copies]); Release(v);
            Emit2("MOVAQ", copy[copies], entry);
            INC(copies)
          ELSIF IsReal(p.type) THEN (* a REAL, an F_floating longword *)
            entry.type := p.type; MoveInto(v, entry); Release(v)
          ELSE
            MoveLong(v, entry); Release(v)
          END
        END;
        p := p.next; a := a.next; INC(i)
      END;
      (* a nested procedure's hidden arguments: for each variable it needs,
         what this procedure has for it, its own or the one it was given -
         the address, then the tag or the lengths *)
      IF nested # NIL THEN
        need := nested.needs;
        WHILE need # NIL DO
          IF FindLocal(need.obj) = NIL THEN
            Unsupported(line, column, "a variable a nested procedure needs, which this procedure does not have")
          ELSE
            v := Variable(need.obj, line, column);
            AddressOf(v, ListEntry(list, n, i)); INC(i);
            IF OpenDims(need.obj.type) > 0 THEN
              FOR dim := 0 TO OpenDims(need.obj.type) - 1 DO
                MoveLong(LengthOf(v, dim), ListEntry(list, n, i)); INC(i)
              END
            ELSIF NeedHasTag(need.obj) THEN
              MoveLong(ParamTag(need.obj), ListEntry(list, n, i)); INC(i)
            END;
            Release(v)
          END;
          need := need.next
        END
      END;
      FreeR0R1(line, column);
      IF (m # NIL) & m.indirect THEN
        (* through the ProcTab, slot i at -4(i+1) from the tag: a VAR
           receiver's tag is its second argument, a pointer's the longword
           before the block *)
        IF first = 2 THEN Instruction2("MOVL", Specifier(ListEntry(list, n, 2)), Reg(1))
        ELSE
          Instruction2("MOVL", Specifier(ListEntry(list, n, 1)), Reg(1));
          Instruction2("MOVL", Displaced(-4, 1), Reg(1))
        END;
        Instruction2("CALLG", Specifier(ListEntry(list, n, 0)),
          VaxInstructions.Displacement(-4 * (m.slot + 1), 1, TRUE))
      ELSE
        Instruction2("CALLG", Specifier(ListEntry(list, n, 0)), CalledRef(callee, symbol, outside))
      END;
      ReleaseSlots(list, n + 1);
      FOR i := 0 TO copies - 1 DO Release(copy[i]) END
    END;
    IF callee # NIL THEN Release(callee) END;
    IF pt.resultType = NIL THEN RETURN NIL END;
    RETURN CallResult(pt.resultType)
  END Call;

  (* a <op> b of two strings, a character array or a string constant on
     each side: POC_STRCMP(a, LEN(a), b, LEN(b)), by CALLG, the addresses
     and the lengths by value, its result in R0 less than, equal to or
     greater than zero as a is less than, equal to or greater than b
     (decided with the user 2026-10-06, section 8; the routine is Phase
     16's) *)
  (* The length of x, an array, its first dimension's, into dst: a fixed
     array's as an immediate, an open array's from where it has it *)
  PROCEDURE ArrayLength(x, dst: Operand);
  BEGIN
    IF x.lens # NIL THEN Emit2("MOVL", LengthOf(x, 0), dst)
    ELSE Instruction2("MOVL", Literal(x.type(Types.ArrayType).length), Specifier(dst))
    END
  END ArrayLength;

  PROCEDURE StringCompare(a, b: Operand; line, column: INTEGER): Operand;
    VAR list: INTEGER;
  BEGIN
    a := AsString(a); b := AsString(b);
    IF ~(a.type IS Types.ArrayType) OR ~(b.type IS Types.ArrayType) THEN
      CannotLower("a comparison of ", a, b, line, column); RETURN Dummy()
    END;
    list := AllocateSlots(5);
    IF list < 0 THEN Unsupported(line, column, "a call when the frame is full"); RETURN Dummy() END;
    Instruction2("MOVL", Literal(4), Specifier(ListEntry(list, 4, 0)));
    AddressOf(a, ListEntry(list, 4, 1));
    ArrayLength(a, ListEntry(list, 4, 2));
    AddressOf(b, ListEntry(list, 4, 3));
    ArrayLength(b, ListEntry(list, 4, 4));
    Release(a); Release(b);
    FreeR0R1(line, column);
    Instruction2("CALLG", Specifier(ListEntry(list, 4, 0)), ExternalRef("POC_STRCMP"));
    AddExternal("POC_STRCMP");
    ReleaseSlots(list, 5);
    RETURN CallResult(longword)
  END StringCompare;

  (* A constant expression, folded: an immediate, a string constant, or
     Dummy, reported, for a constant outside the slice *)
  (* A REAL or LONGREAL constant (section 14, item 9) as an immediate, in
     text that MACRO rounds to F_ or G_floating once, as the VAX rounds
     (MACRO 9.2.8.3): the numeral as written when the value is one
     (Types.ValueDesc.realText, its "D" made "E"), else the shortest text
     that reads back to the value (ModuleInterface.FormatReal), as for a
     .sym file, spelt otherwise when MACRO would round it away from the
     front end's value (NotHalfway). Zero is "0.0": the VAX has no -0.0, and MACRO writes the
     sign of #-0.0, which makes it a reserved operand. MAX and MIN of the
     type, IEEE 754's largest values as the front end folds them, are the
     VAX format's largest instead, half as much (when poc runs on the VAX
     the front end folds them to those already,
     ConstantEvaluator.vaxHost); any other value beyond
     those is an error, as it is to MACRO. A value too small for the
     format is 0, as MACRO and the hardware make it (checked on the
     development system). *)
  (* text, a real numeral for MACRO-32 of the type t, unchanged unless it
     lies exactly halfway between two numbers of t's VAX format
     (DecimalToDouble.Halfway), where MACRO rounds away from zero (MACRO
     9.2.8.3, which 1.0E23 meets for a G_floating) and the front end, the
     encoder of poc's objects and the LLVM backend round to even: then
     the number they round to, in 9 significant digits for an F_floating
     or 17 for a G_floating, which are never halfway (10^-8 < 2^-24 and
     10^-16 < 2^-53 make the digits' spacing below half the format's).
     Phase 18 step 6d (doc/developer/vax-object-language.md, section
     17.6). *)
  PROCEDURE NotHalfway(t: Types.Type; VAR text: ARRAY OF CHAR);
    VAR numeral, digits: ARRAY 64 OF CHAR; value: LONGREAL; i, j, precision, exponent10: INTEGER; halfway: BOOLEAN;
  BEGIN
    i := 0; IF (text[0] = "-") OR (text[0] = "+") THEN i := 1 END;
    j := 0;
    WHILE (text[i] # 0X) & (j < LEN(numeral) - 1) DO numeral[j] := text[i]; INC(i); INC(j) END;
    numeral[j] := 0X;
    IF t = Types.Real THEN
      halfway := DecimalToDouble.Halfway(numeral, 24, -151, 103);
      precision := 9
    ELSE
      halfway := DecimalToDouble.Halfway(numeral, 53, -1076, 970);
      precision := 17
    END;
    IF halfway THEN
      IF t = Types.Real THEN value := DecimalToDouble.ParseSingle(numeral)
      ELSE value := DecimalToDouble.Parse(numeral)
      END;
      DecimalToDouble.Digits(value, precision, digits, exponent10);
      IF text[0] = "-" THEN COPY("-", text) ELSE text[0] := 0X END;
      AppendChar(text, digits[0]); AppendChar(text, ".");
      i := 1; WHILE i < precision DO AppendChar(text, digits[i]); INC(i) END;
      AppendChar(text, "E"); AppendInt(text, exponent10)
    END
  END NotHalfway;

  PROCEDURE RealConstant(v: Types.Value; line, column: INTEGER): Operand;
    VAR bound: Types.Value; magnitude, largest: LONGREAL; text: ARRAY 64 OF CHAR; ok: BOOLEAN; i: INTEGER;
        message: ARRAY 256 OF CHAR;
  BEGIN
    ok := ConstantEvaluator.MaxMinBound(v.type, TRUE, bound);
    IF ConstantEvaluator.vaxHost THEN largest := bound.realVal ELSE largest := bound.realVal / 2.0D0 END;
    magnitude := ABS(v.realVal);
    i := 0; IF v.realText # NIL THEN WHILE v.realText[i] # 0X DO INC(i) END END;
    IF magnitude = 0.0D0 THEN
      COPY("0.0", text)
    ELSIF magnitude = bound.realVal THEN
      IF v.realVal < 0.0D0 THEN largest := -largest END;
      ModuleInterface.FormatReal(largest, FALSE, text, ok)
    ELSIF magnitude > largest THEN
      COPY("a ", message);
      Types.Describe(v.type, message); Append(message, " constant too large for the VAX, whose largest ");
      Types.Describe(v.type, message); Append(message, " is ");
      ModuleInterface.FormatReal(largest, FALSE, text, ok); Append(message, text);
      Diagnostics.Error(line, column, message);
      RETURN Dummy()
    ELSIF (i > 0) & (i < realTextLength) THEN
      COPY(v.realText^, text)
    ELSE
      ModuleInterface.FormatReal(v.realVal, FALSE, text, ok)
    END;
    i := 0;
    WHILE text[i] # 0X DO IF text[i] = "D" THEN text[i] := "E" END; INC(i) END;
    NotHalfway(v.type, text);
    RETURN RealImmediate(v.type, text)
  END RealConstant;

  PROCEDURE Constant(e: SyntaxTree.ExprNode): Operand;
    VAR v: Types.Value; x: Operand;
  BEGIN
    v := ConstantEvaluator.Evaluate(e, scope);
    IF v.type = Types.Undefined THEN RETURN Dummy() END;
    IF (v.kind = Types.intValue) & Types.IsInteger(v.type) & (Suffix(v.type) # 0X) THEN
      x := Immediate(v.type, v.intVal); x.constant := v;
      RETURN x
    ELSIF v.kind = Types.boolValue THEN
      IF v.boolVal THEN RETURN Immediate(Types.Boolean, 1) ELSE RETURN Immediate(Types.Boolean, 0) END
    ELSIF v.kind = Types.charValue THEN
      RETURN Immediate(Types.Char, ORD(v.charVal))
    ELSIF (v.kind = Types.stringValue) & (v.stringVal[0] # 0X) & (v.stringVal[1] = 0X) THEN
      RETURN Immediate(Types.Char, ORD(v.stringVal[0]))
    ELSIF (v.kind = Types.setValue) & (v.type = Types.Set) & (v.setHigh = {}) THEN
      x := Immediate(Types.Set, 0); x.bits := v.setLow;
      RETURN x
    ELSIF v.kind = Types.stringValue THEN
      RETURN StringOperand(v.stringVal, 0)
    ELSIF v.kind = Types.realValue THEN
      RETURN RealConstant(v, e.line, e.column)
    ELSIF v.kind = Types.setValue THEN (* a SYSTEM.SET64: its low and high longwords *)
      x := Immediate(Types.Set64, 0); x.bits := v.setLow; x.bitsHigh := v.setHigh;
      RETURN x
    ELSIF v.kind = Types.nilValue THEN
      RETURN Immediate(Types.NilType, 0)
    ELSIF v.kind = Types.structuredValue THEN
      RETURN StructuredOperand(v)
    ELSE
      Unsupported(e.line, e.column, "a structured constant (Phase 16)")
    END;
    RETURN Dummy()
  END Constant;

  (* A procedure as a value (section 14, item 7): the address of its entry
     mask, MOVAB, into dest when that is a longword, else a register. An
     external ["VMS"] one, SYSTEM.VAL(SYSTEM.ADDRESS, E)'s operand, is named
     by its linkage name in general mode, as a call names it *)
  PROCEDURE ProcedureValue(obj: SymbolTable.Object; dest: Operand; line, column: INTEGER): Operand;
    VAR x, r: Operand;
  BEGIN
    x := NewOperand(memory, obj.type);
    ProcedureSymbol(obj, x.symbol);
    IF (HomeOf(obj) # NIL) OR (obj.externalConvention # NIL) THEN x.outside := TRUE; AddExternal(x.symbol) END;
    IF (dest # NIL) & (Suffix(dest.type) = "L") THEN r := dest ELSE r := NewRegister(obj.type, line, column) END;
    Emit2("MOVAB", x, r);
    RETURN r
  END ProcedureValue;

  PROCEDURE Designator(e: SyntaxTree.DesignatorExprNode; dest: Operand): Operand;
    VAR obj: SymbolTable.Object; d: SyntaxTree.Designator; x, tag: Operand; text: ARRAY 160 OF CHAR;
  BEGIN
    d := e.designator;
    IF IsGuardCall(e) THEN
      obj := Resolve(d.qualifier, d.name, e.line, e.column);
      IF ~IsParamType(TypeOf(obj)) THEN
        COPY("a value of type ", text); Types.Describe(TypeOf(obj), text); AppendWhen(TypeOf(obj), text);
        Unsupported(e.line, e.column, text); RETURN Dummy()
      END;
      x := Locate(d, obj, e.line, e.column);
      (* a VAR record parameter's own tag is tested; a pointer's is its
         block's *)
      IF x.type IS Types.PointerType THEN tag := NIL ELSE tag := ParamTag(obj) END;
      Guard(x, e.args(SyntaxTree.DesignatorExprNode).designator.qualifier,
        e.args(SyntaxTree.DesignatorExprNode).designator.name, tag, e.line, e.column);
      RETURN x
    ELSIF e.hasParens THEN
      x := Call(d, e.args, e.line, e.column);
      IF x = NIL THEN RETURN Dummy() END;
      RETURN x
    END;
    obj := Resolve(d.qualifier, d.name, e.line, e.column);
    IF (obj # NIL) & (obj.class = SymbolTable.procClass) & IsProcedureType(obj.type)
       & ((obj.externalConvention = NIL) OR Names.Equals(obj.externalConvention, "VMS")) & (d.selectors = NIL) THEN
      (* an external one only as SYSTEM.VAL(SYSTEM.ADDRESS, E), which the
         checker allows nowhere else (PLAN.md, "Ongoing language
         enhancements", item 3) *)
      RETURN ProcedureValue(obj, dest, e.line, e.column)
    ELSIF (IsStructuredConstObject(obj) OR ConstantEvaluator.IsStringConstant(obj)) & (d.selectors # NIL) THEN
      (* an element or a field of one, its selector not constant; or a
         character of a string constant, its index not constant *)
      RETURN Locate(d, obj, e.line, e.column)
    ELSIF (obj = NIL) OR (obj.class # SymbolTable.varClass) THEN
      Unsupported(e.line, e.column, "this designator as a value"); RETURN Dummy()
    END;
    IF ~IsParamType(TypeOf(obj)) THEN
      COPY("a value of type ", text); Types.Describe(TypeOf(obj), text); AppendWhen(TypeOf(obj), text);
      Unsupported(e.line, e.column, text); RETURN Dummy()
    END;
    RETURN Locate(d, obj, e.line, e.column)
  END Designator;

  (* Where the result of an operation of type t on a and b goes: dest when
     it is as wide, else a's or b's register when one is, else a new
     register *)
  PROCEDURE Target(t: Types.Type; a, b, dest: Operand; line, column: INTEGER): Operand;
  BEGIN
    IF (dest # NIL) & (Suffix(dest.type) = Suffix(t)) THEN RETURN dest
    ELSIF (a.kind = register) & (Suffix(a.type) = Suffix(t)) THEN RETURN a
    ELSIF (b # NIL) & (b.kind = register) & (Suffix(b.type) = Suffix(t)) THEN RETURN b
    ELSE RETURN NewRegisterBeside(t, a, b, line, column)
    END
  END Target;

  PROCEDURE Done(x, result: Operand);
  BEGIN
    IF (x # NIL) & (x # result) THEN Release(x) END
  END Done;

  (* result := a <op> b in one instruction (ADD, SUB, MUL, BIS, BIC, XOR),
     the two-operand form when the result is a's location, or b's for an
     operation that commutes; INC and DEC for adding or subtracting 1. For
     SUB and BIC the result is a - b, a AND NOT b. *)
  PROCEDURE Arithmetic(base: ARRAY OF CHAR; commutes: BOOLEAN; t: Types.Type; a, b, dest: Operand;
                       line, column: INTEGER): Operand;
    VAR result: Operand; s: CHAR; op: ARRAY 8 OF CHAR;
  BEGIN
    s := Suffix(t);
    result := Target(t, a, b, dest, line, column);
    IF Same(result, a) THEN
      IF IsImmediateValue(b, 1) & ((base = "ADD") OR (base = "SUB")) THEN
        IF base = "ADD" THEN Op("INC", s, "", op) ELSE Op("DEC", s, "", op) END;
        Emit1(op, result)
      ELSIF IsImmediateValue(b, -1) & (base = "ADD") THEN
        Op("DEC", s, "", op); Emit1(op, result)
      ELSE
        Op(base, s, "2", op); Emit2(op, b, result)
      END
    ELSIF commutes & Same(result, b) THEN
      IF IsImmediateValue(a, 1) & (base = "ADD") THEN Op("INC", s, "", op); Emit1(op, result)
      ELSE Op(base, s, "2", op); Emit2(op, a, result)
      END
    ELSE
      Op(base, s, "3", op); Emit3(op, b, a, result)
    END;
    Done(a, result); Done(b, result);
    result.type := t;
    RETURN result
  END Arithmetic;

  (* Whether dest, a quadword, can be written before b is read: b is not in
     memory, or is dest itself, or is a variable or slot named apart from
     dest's (a symbol or a frame offset, with no register in either) whose
     8 bytes do not reach dest's. A register-based operand can hold any
     address: r[i + j] := r[i + j] + p wrote p into r[i + j], through one
     register, and then added r[i + j], through another, to itself (until
     2026-10-11; found by POC.EXE on the guest, in VaxTypes'
     MultiplyByPrime). *)
  PROCEDURE WritableBefore(dest, b: Operand): BOOLEAN;
  BEGIN
    IF (b.kind # memory) OR Same(b, dest) THEN RETURN TRUE
    ELSIF (dest.kind # memory) THEN RETURN TRUE
    ELSIF (b.baseOp # NIL) OR (dest.baseOp # NIL) OR b.deferred OR dest.deferred
          OR (b.index # NIL) OR (dest.index # NIL) THEN RETURN FALSE
    ELSIF b.symbol # dest.symbol THEN RETURN TRUE
    ELSE RETURN (b.onAP # dest.onAP) OR (ABS(b.offset - dest.offset) >= 8)
    END
  END WritableBefore;

  (* a + b or a - b on quadwords: ADDL2/ADWC, SUBL2/SBWC on the result's
     two longwords; into dest only when a is there already or dest can be
     written before b is read (WritableBefore) *)
  PROCEDURE QuadAddSub(add: BOOLEAN; t: Types.Type; a, b, dest: Operand; line, column: INTEGER): Operand;
    VAR result, swap: Operand; low, high: ARRAY 8 OF CHAR;
  BEGIN
    IF add & ~Same(a, dest) & (Same(b, dest) OR (b.kind = register) & (a.kind # register)) THEN
      swap := a; a := b; b := swap
    END;
    IF (dest # NIL) & (Suffix(dest.type) = "Q") & ~(Same(b, dest) & ~Same(a, dest))
       & (Same(a, dest) OR WritableBefore(dest, b)) THEN result := dest
    ELSIF a.kind = register THEN result := a
    ELSE result := NewRegisterBeside(t, a, b, line, column)
    END;
    result.type := t;
    MoveInto(a, result);
    IF add THEN COPY("ADDL2", low); COPY("ADWC", high) ELSE COPY("SUBL2", low); COPY("SBWC", high) END;
    Instruction2(low, HalfSpecifier(b, 0), HalfSpecifier(result, 0));
    Instruction2(high, HalfSpecifier(b, 1), HalfSpecifier(result, 1));
    Done(a, result); Done(b, result);
    RETURN result
  END QuadAddSub;

  (* x, a SET or a SYSTEM.SET64, as a SYSTEM.SET64 (section 14, item 11):
     a SET zero-extended, its high longword clear *)
  PROCEDURE ToSet64(x: Operand; line, column: INTEGER): Operand;
    VAR r: Operand;
  BEGIN
    IF x.type = Types.Set64 THEN RETURN x
    ELSIF x.kind = immediate THEN x.type := Types.Set64; x.bitsHigh := {}; RETURN x
    END;
    r := NewRegisterBeside(Types.Set64, x, NIL, line, column);
    MoveInto(x, r);
    Release(x);
    RETURN r
  END ToSet64;

  (* a <op> b on two SYSTEM.SET64s, base BIS, BIC or XOR on each of the
     result's longwords, as QuadAddSub *)
  PROCEDURE QuadSet(base: ARRAY OF CHAR; commutes: BOOLEAN; a, b, dest: Operand; line, column: INTEGER): Operand;
    VAR result, swap: Operand; op: ARRAY 8 OF CHAR; from: OperandSpecifier; half: INTEGER;
  BEGIN
    IF commutes & ~Same(a, dest) & (Same(b, dest) OR (b.kind = register) & (a.kind # register)) THEN
      swap := a; a := b; b := swap
    END;
    IF (dest # NIL) & (Suffix(dest.type) = "Q") & ~(Same(b, dest) & ~Same(a, dest))
       & (Same(a, dest) OR WritableBefore(dest, b)) THEN result := dest
    ELSIF a.kind = register THEN result := a
    ELSE result := NewRegisterBeside(Types.Set64, a, b, line, column)
    END;
    result.type := Types.Set64;
    MoveInto(a, result);
    COPY(base, op); Append(op, "L2");
    FOR half := 0 TO 1 DO
      from := HalfSpecifier(b, half);
      IF ~IsHexZero(from) THEN Instruction2(op, from, HalfSpecifier(result, half)) END
    END;
    Done(a, result); Done(b, result);
    RETURN result
  END QuadSet;

  (* NOT x, x a SYSTEM.SET64: a constant's bits, or MCOML of each longword
     into a register pair *)
  PROCEDURE Complement64(x: Operand; line, column: INTEGER): Operand;
    VAR r: Operand; half: INTEGER;
  BEGIN
    IF x.kind = immediate THEN x.bits := -x.bits; x.bitsHigh := -x.bitsHigh; RETURN x END;
    IF x.kind = register THEN r := x ELSE r := NewRegisterBeside(Types.Set64, x, NIL, line, column) END;
    FOR half := 0 TO 1 DO
      Instruction2("MCOML", HalfSpecifier(x, half), HalfSpecifier(r, half))
    END;
    Done(x, r); r.type := Types.Set64;
    RETURN r
  END Complement64;

  (* a DIV b or a MOD b, floored (LLVMCodeGenerator.GenerateDivMod): q and
     r truncated by DIVx3 and multiplying back, then, when r # 0 and its
     sign is not b's, q - 1 and r + b *)
  PROCEDURE DivMod(isDiv: BOOLEAN; t: Types.Type; a, b: Operand; line, column: INTEGER): Operand;
    VAR q, r: Operand; s: CHAR; op: ARRAY 8 OF CHAR; done: ARRAY 16 OF CHAR;
  BEGIN
    s := Suffix(t);
    a.pinned := TRUE; b.pinned := TRUE;
    q := NewRegister(t, line, column); q.pinned := TRUE;
    r := NewRegister(t, line, column);
    a.pinned := FALSE; b.pinned := FALSE; q.pinned := FALSE;
    NewLabel(done);
    Op("DIV", s, "3", op); Emit3(op, b, a, q);
    Op("MUL", s, "3", op); Emit3(op, q, b, r);
    Op("SUB", s, "3", op); Emit3(op, r, a, r);
    Instruction1("BEQL", LabelRef(done));
    IF isDiv THEN
      Op("XOR", s, "2", op); Emit2(op, b, r);
      Instruction1("BGEQ", LabelRef(done));
      Op("DEC", s, "", op); Emit1(op, q)
    ELSE
      Op("XOR", s, "3", op); Emit3(op, b, r, q);
      Instruction1("BGEQ", LabelRef(done));
      Op("ADD", s, "2", op); Emit2(op, b, r)
    END;
    EmitLabel(done);
    Release(a); Release(b);
    IF isDiv THEN Release(r); RETURN q ELSE Release(q); RETURN r END
  END DivMod;

  (* x, a quadword or a LONGREAL, where a runtime routine may take its
     address: a variable where it is, any other value copied to two slots
     of the frame *)
  PROCEDURE InMemory(VAR x: Operand);
    VAR m: Operand;
  BEGIN
    IF x.kind # memory THEN
      m := NewOperand(memory, x.type);
      m.slot := AllocateSlots(2); m.slots := 2; m.offset := SlotOffset(m.slot, 2);
      MoveInto(x, m); Release(x); x := m
    END
  END InMemory;

  (* A HUGEINT a * b, a DIV b or a MOD b: a call of poc's runtime (section
     7), name(a, b), each by reference (InMemory), its result in R0 and
     R1 *)
  PROCEDURE QuadRuntime(name: ARRAY OF CHAR; t: Types.Type; a, b: Operand; line, column: INTEGER): Operand;
    VAR list: INTEGER; x: Operand;
  BEGIN
    InMemory(a); InMemory(b);
    list := AllocateSlots(3);
    IF list < 0 THEN Unsupported(line, column, "a call when the frame is full"); RETURN Dummy() END;
    Instruction2("MOVL", Literal(2), Specifier(ListEntry(list, 2, 0)));
    Emit2("MOVAQ", a, ListEntry(list, 2, 1));
    Emit2("MOVAQ", b, ListEntry(list, 2, 2));
    FreeR0R1(line, column);
    Instruction2("CALLG", Specifier(ListEntry(list, 2, 0)), ExternalRef(name));
    AddExternal(name);
    ReleaseSlots(list, 3); Release(a); Release(b);
    x := CallResult(t);
    RETURN x
  END QuadRuntime;

  (* name(x), a call of poc's runtime with x, a quadword or a LONGREAL, by
     reference (InMemory): its result, of type t, in R0, or R0 and R1 *)
  PROCEDURE RuntimeOf(name: ARRAY OF CHAR; x: Operand; t: Types.Type; line, column: INTEGER): Operand;
    VAR list: INTEGER;
  BEGIN
    InMemory(x);
    list := AllocateSlots(2);
    IF list < 0 THEN Unsupported(line, column, "a call when the frame is full"); RETURN Dummy() END;
    Instruction2("MOVL", Literal(1), Specifier(ListEntry(list, 1, 0)));
    Emit2("MOVAQ", x, ListEntry(list, 1, 1));
    FreeR0R1(line, column);
    Instruction2("CALLG", Specifier(ListEntry(list, 1, 0)), ExternalRef(name));
    AddExternal(name);
    ReleaseSlots(list, 2); Release(x);
    RETURN CallResult(t)
  END RuntimeOf;

  (* The low longword of x, a quadword, as an operand of its own: the
     register Rn of a pair, or the first four bytes of a location *)
  PROCEDURE LowHalf(x: Operand): Operand;
    VAR h: Operand;
  BEGIN
    NEW(h); h^ := x^; h.type := longword; h.slot := -1; h.ownsBase := FALSE; h.ownsIndex := FALSE;
    h.nextLive := NIL;
    RETURN h
  END LowHalf;

  (* k when x is an immediate 2^k of 1..2^62, else -1 *)
  PROCEDURE PowerOfTwo(x: Operand): INTEGER;
    VAR v: LONGINT; k: INTEGER;
  BEGIN
    IF (x.kind # immediate) OR (x.value <= 0) THEN RETURN -1 END;
    v := x.value; k := 0;
    WHILE ~ODD(v) DO v := v DIV 2; INC(k) END;
    IF v = 1 THEN RETURN k ELSE RETURN -1 END
  END PowerOfTwo;

  (* a DIV 2^k or a MOD 2^k, a a quadword of type t, floored, with no call
     of the runtime: DIV by ASHQ #-k, which rounds toward minus infinity as
     DIV does, and for an unsigned t the k bits it filled with the sign
     cleared; MOD, whose value is a's low k bits for a signed a too, by
     BICL3 of the bits above them: the low longword's and a clear high one
     for k < 32, else the high longword's *)
  PROCEDURE QuadDivModByPowerOfTwo(isDiv, unsigned: BOOLEAN; t: Types.Type; a: Operand; k: INTEGER;
                                   line, column: INTEGER): Operand;
    VAR r: Operand;
  BEGIN
    IF a.kind = register THEN r := a ELSE r := NewRegisterBeside(t, a, NIL, line, column) END;
    IF isDiv THEN
      Instruction3("ASHQ", Literal(-k), Specifier(a), Specifier(r));
      IF unsigned & (k > 0) THEN
        IF k < 32 THEN
          Instruction2("BICL2", VaxInstructions.Hexadecimal({32 - k .. 31}), HalfSpecifier(r, 1))
        ELSE
          Instruction1("CLRL", HalfSpecifier(r, 1));
          IF k > 32 THEN Instruction2("BICL2", VaxInstructions.Hexadecimal({64 - k .. 31}), HalfSpecifier(r, 0)) END
        END
      END
    ELSIF k < 32 THEN
      Instruction3("BICL3", VaxInstructions.Hexadecimal({k .. 31}), HalfSpecifier(a, 0), HalfSpecifier(r, 0));
      Instruction1("CLRL", HalfSpecifier(r, 1))
    ELSE
      IF r # a THEN Instruction2("MOVL", HalfSpecifier(a, 0), HalfSpecifier(r, 0)) END;
      IF k = 32 THEN Instruction1("CLRL", HalfSpecifier(r, 1))
      ELSE Instruction3("BICL3", VaxInstructions.Hexadecimal({k - 32 .. 31}), HalfSpecifier(a, 1), HalfSpecifier(r, 1))
      END
    END;
    Done(a, r);
    r.type := t;
    RETURN r
  END QuadDivModByPowerOfTwo;

  (* a DIV 2^k or a MOD 2^k, a a longword of type t, floored, in one or two
     instructions rather than DivMod's four and a branch (PLAN.md,
     "Ongoing implementation enhancements", 21): DIV by ASHL #-k, which
     rounds toward minus infinity as DIV does, and for an unsigned t the k
     bits it filled with the sign cleared; MOD, a's low k bits for a signed
     a too, by BICL3 of the bits above them *)
  PROCEDURE LongDivModByPowerOfTwo(isDiv, unsigned: BOOLEAN; t: Types.Type; a, dest: Operand; k: INTEGER;
                                   line, column: INTEGER): Operand;
    VAR r: Operand;
  BEGIN
    r := Target(t, a, NIL, dest, line, column);
    IF isDiv THEN
      Instruction3("ASHL", Literal(-k), Specifier(a), Specifier(r));
      IF unsigned & (k > 0) THEN Instruction2("BICL2", VaxInstructions.Hexadecimal({32 - k .. 31}), Specifier(r)) END
    ELSIF Same(r, a) THEN
      Instruction2("BICL2", VaxInstructions.Hexadecimal({k .. 31}), Specifier(r))
    ELSE
      Instruction3("BICL3", VaxInstructions.Hexadecimal({k .. 31}), Specifier(a), Specifier(r))
    END;
    Done(a, r);
    r.type := t;
    RETURN r
  END LongDivModByPowerOfTwo;

  (* a DIV b or a MOD b of a CARD type t, a and b of it, unsigned, where
     truncation and flooring agree (section 20, proposal 3): a CARD8 or a
     CARD16 zero-extended to longwords, DIVL3, and the remainder by MULL3
     and SUBL3, the values being below 2^16 so that the signed divide is
     the unsigned one; a CARD32 by a power of two in place
     (LongDivModByPowerOfTwo), by any other divisor zero-extended to
     quadwords and divided by POC_HDIV or POC_HMOD, exact for values below 2^32, its result the low
     longword; a CARD64 by POC_CDIV or POC_CMOD. A zero divisor is the
     VAX's divide-by-zero trap, as for the signed types. *)
  PROCEDURE CardDivMod(isDiv: BOOLEAN; t: Types.Type; a, b: Operand; line, column: INTEGER): Operand;
    VAR q, r, x: Operand; k: INTEGER;
  BEGIN
    k := PowerOfTwo(b);
    IF IsQuad(a) & (k >= 0) THEN
      Release(b);
      RETURN QuadDivModByPowerOfTwo(isDiv, TRUE, t, a, k, line, column)
    ELSIF IsQuad(a) THEN
      IF isDiv THEN RETURN QuadRuntime("POC_CDIV", t, a, b, line, column)
      ELSE RETURN QuadRuntime("POC_CMOD", t, a, b, line, column)
      END
    ELSIF (Suffix(t) = "L") & (k >= 0) THEN
      Release(b);
      RETURN LongDivModByPowerOfTwo(isDiv, TRUE, t, a, NIL, k, line, column)
    ELSIF Suffix(t) = "L" THEN
      a := InRegister(Widen(a, Types.Card64, line, column), line, column);
      b := Widen(b, Types.Card64, line, column);
      IF k >= 0 THEN Release(b); x := QuadDivModByPowerOfTwo(isDiv, TRUE, Types.Card64, a, k, line, column)
      ELSIF isDiv THEN x := QuadRuntime("POC_HDIV", Types.Card64, a, b, line, column)
      ELSE x := QuadRuntime("POC_HMOD", Types.Card64, a, b, line, column)
      END;
      r := NewRegisterBeside(t, x, NIL, line, column);
      Emit2("MOVL", LowHalf(x), r);
      Release(x);
      RETURN r
    END;
    a := Widen(a, Types.Card32, line, column); b := Widen(b, Types.Card32, line, column);
    a.pinned := TRUE; b.pinned := TRUE;
    q := NewRegister(Types.Card32, line, column);
    a.pinned := FALSE; b.pinned := FALSE;
    Emit3("DIVL3", b, a, q);
    IF isDiv THEN
      Release(a); Release(b);
      q.type := t;
      RETURN q
    END;
    q.pinned := TRUE;
    r := NewRegister(Types.Card32, line, column);
    q.pinned := FALSE;
    Emit3("MULL3", q, b, r);
    Emit3("SUBL3", r, a, r);
    Release(q); Release(a); Release(b);
    r.type := t;
    RETURN r
  END CardDivMod;

  (* x, a number, as a value of the real type t (section 14, item 9): x
     itself when of type t, an integer constant as an immediate of t, which
     MACRO converts; a quadword by POC_QTOG, which gives a LONGREAL rounded
     once, then CVTGF for a REAL; anything else converted by CVT into a
     register (MoveInto) - a REAL constant too, at run time, as LLVM's
     fpext. A CARD is its unsigned value, rounded once (section 20,
     proposal 4): a CARD8 or CARD16 zero-extended to a longword, then
     CVTLF or CVTLG; a CARD32 by CVTLG, with 2^32 added when the longword
     is negative, both exact, then CVTGF for a REAL; a CARD64 by POC_CTOG,
     then CVTGF for a REAL, rounded twice then as a HUGEINT is. A CARD64
     constant above MAX(HUGEINT) is a value in registers first. *)
  PROCEDURE AsReal(x: Operand; t: Types.Type; line, column: INTEGER): Operand;
    VAR r: Operand; done: ARRAY 16 OF CHAR;
  BEGIN
    IF x.type = t THEN RETURN x
    ELSIF (x.kind = immediate) & ~IsReal(x.type) & ((x.value >= 0) OR ~IsCardinal(x.type)) THEN
      RETURN IntegerRealImmediate(t, x.value)
    ELSIF IsCardinal(x.type) & IsQuad(x) THEN
      x := RuntimeOf("POC_CTOG", x, Types.LongReal, line, column);
      IF t = Types.LongReal THEN RETURN x END
    ELSIF IsCardinal(x.type) & (Suffix(x.type) = "L") THEN
      r := NewRegisterBeside(Types.LongReal, x, NIL, line, column);
      Emit2("CVTLG", x, r);
      NewLabel(done);
      Instruction1("BGEQ", LabelRef(done));
      Emit2("ADDG2", RealImmediate(Types.LongReal, "4294967296.0"), r);
      EmitLabel(done);
      Release(x); x := r;
      IF t = Types.LongReal THEN RETURN x END
    ELSIF IsCardinal(x.type) THEN
      x := Widen(x, Types.Card32, line, column);
      x.type := longword (* its value, which is not negative *)
    ELSIF IsQuad(x) THEN
      x := RuntimeOf("POC_QTOG", x, Types.LongReal, line, column);
      IF t = Types.LongReal THEN RETURN x END
    END;
    r := NewRegisterBeside(t, x, NIL, line, column);
    MoveInto(x, r); Release(x);
    RETURN r
  END AsReal;

  (* Whether values of type t are compared unsigned: CHAR and the CARDs *)
  PROCEDURE IsUnsigned(t: Types.Type): BOOLEAN;
  BEGIN
    RETURN (t = Types.Char) OR IsCardinal(t)
  END IsUnsigned;

  (* x, an immediate integer of a constant expression next to other, a
     CARD, typed as Types.ConstantOperandType types it, as the checker and
     the LLVM backend do (section 20, proposal 1): c + 300, c a CARD8, is
     a CARD16 operation. Next to a signed operand it keeps its type. *)
  PROCEDURE AdoptConstantType(x, other: Operand);
  BEGIN
    IF (x.kind = immediate) & (x.constant # NIL) & IsCardinal(other.type) & ~IsCardinal(x.type) THEN
      x.type := Types.ConstantOperandType(x.constant, other.type)
    END
  END AdoptConstantType;

  (* The branch taken when a <op> b is false, a and b compared by CMP a, b:
     signed for integers, unsigned for CHAR and the CARDs (section 20,
     proposal 2) *)
  PROCEDURE FalseBranch(op: INTEGER; unsigned: BOOLEAN; VAR branch: ARRAY OF CHAR);
  BEGIN
    IF op = Lexer.equal THEN COPY("BNEQ", branch)
    ELSIF op = Lexer.notEqual THEN COPY("BEQL", branch)
    ELSIF op = Lexer.less THEN COPY("BGEQ", branch)
    ELSIF op = Lexer.lessEqual THEN COPY("BGTR", branch)
    ELSIF op = Lexer.greater THEN COPY("BLEQ", branch)
    ELSE COPY("BLSS", branch)
    END;
    IF unsigned & (op # Lexer.equal) & (op # Lexer.notEqual) THEN AppendChar(branch, "U") END
  END FalseBranch;

  (* The relation that is true when a <op> b is false *)
  PROCEDURE Negated(op: INTEGER): INTEGER;
  BEGIN
    IF op = Lexer.equal THEN RETURN Lexer.notEqual
    ELSIF op = Lexer.notEqual THEN RETURN Lexer.equal
    ELSIF op = Lexer.less THEN RETURN Lexer.greaterEqual
    ELSIF op = Lexer.lessEqual THEN RETURN Lexer.greater
    ELSIF op = Lexer.greater THEN RETURN Lexer.lessEqual
    ELSE RETURN Lexer.less
    END
  END Negated;

  (* A BOOLEAN register, cleared before a test that sets it to 1 *)
  PROCEDURE NewFlag(a, b: Operand; line, column: INTEGER): Operand;
    VAR d: Operand;
  BEGIN
    d := NewRegisterBeside(Types.Boolean, a, b, line, column);
    Emit1("CLRB", d);
    RETURN d
  END NewFlag;

  PROCEDURE SetFlag(d: Operand; label: ARRAY OF CHAR);
  BEGIN
    Instruction2("MOVB", Literal(1), Specifier(d));
    EmitLabel(label)
  END SetFlag;

  (* CMPL a, b, or TSTL a when b is zero *)
  PROCEDURE Compare(a, b: OperandSpecifier; bIsZero: BOOLEAN);
  BEGIN
    IF bIsZero THEN Instruction1("TSTL", a)
    ELSE Instruction2("CMPL", a, b)
    END
  END Compare;

  (* HUGEINT a <op> b, as branches: the high longwords signed, then,
     when they are equal, the low ones unsigned; a CARD64's high longwords
     unsigned too (section 20, proposal 2). With toTrue, a true relation
     branches to isTrue and a false one falls through; otherwise a false
     one branches to isFalse, and a true one reaches isTrue (made by the
     caller for any op but =), which ends the branches. a and b
     released *)
  PROCEDURE QuadBranches(op: INTEGER; a, b: Operand; isFalse, isTrue: ARRAY OF CHAR; toTrue: BOOLEAN);
    VAR low: ARRAY 8 OF CHAR;
  BEGIN
    Compare(HalfSpecifier(a, 1), HalfSpecifier(b, 1), IsZero(b));
    IF op = Lexer.equal THEN Instruction1("BNEQ", LabelRef(isFalse))
    ELSIF op = Lexer.notEqual THEN Instruction1("BNEQ", LabelRef(isTrue))
    ELSIF IsCardinal(a.type) & ((op = Lexer.less) OR (op = Lexer.lessEqual)) THEN
      Instruction1("BLSSU", LabelRef(isTrue)); Instruction1("BGTRU", LabelRef(isFalse))
    ELSIF IsCardinal(a.type) THEN Instruction1("BGTRU", LabelRef(isTrue)); Instruction1("BLSSU", LabelRef(isFalse))
    ELSIF (op = Lexer.less) OR (op = Lexer.lessEqual) THEN Instruction1("BLSS", LabelRef(isTrue)); Instruction1("BGTR", LabelRef(isFalse))
    ELSE Instruction1("BGTR", LabelRef(isTrue)); Instruction1("BLSS", LabelRef(isFalse))
    END;
    Compare(HalfSpecifier(a, 0), HalfSpecifier(b, 0), IsZero(b));
    IF toTrue THEN
      FalseBranch(Negated(op), TRUE, low);
      Instruction1(low, LabelRef(isTrue))
    ELSE
      FalseBranch(op, TRUE, low);
      Instruction1(low, LabelRef(isFalse));
      IF op # Lexer.equal THEN EmitLabel(isTrue) END
    END;
    Release(a); Release(b)
  END QuadBranches;

  (* HUGEINT a <op> b, as a BOOLEAN in a register (QuadBranches) *)
  PROCEDURE QuadRelation(op: INTEGER; a, b: Operand; line, column: INTEGER): Operand;
    VAR d: Operand; isTrue, isFalse: ARRAY 16 OF CHAR;
  BEGIN
    d := NewFlag(a, b, line, column);
    IF op # Lexer.equal THEN NewLabel(isTrue) ELSE isTrue := "" END;
    NewLabel(isFalse);
    QuadBranches(op, a, b, isFalse, isTrue, FALSE);
    SetFlag(d, isFalse);
    RETURN d
  END QuadRelation;

  (* a and b, for a <op> b, widened to one integer type, or made the wider
     of two numbers when either is real (CMPF, CMPG: their condition codes
     are signed); FALSE, reported, for operands that cannot be compared
     so *)
  PROCEDURE PrepareRelation(op: INTEGER; VAR a, b: Operand; line, column: INTEGER): BOOLEAN;
    VAR t: Types.Type;
  BEGIN
    IF Types.IsNumeric(a.type) & Types.IsNumeric(b.type) & (IsReal(a.type) OR IsReal(b.type)) THEN
      t := Types.WiderOf(a.type, b.type);
      a := AsReal(a, t, line, column); b := AsReal(b, t, line, column)
    ELSIF Types.IsInteger(a.type) & Types.IsInteger(b.type) THEN
      AdoptConstantType(a, b); AdoptConstantType(b, a);
      t := Types.WiderOf(a.type, b.type);
      a := Widen(a, t, line, column); b := Widen(b, t, line, column)
    ELSIF Types.IsSet(a.type) & Types.IsSet(b.type) & (a.type # b.type) THEN
      (* a SET and a SYSTEM.SET64: the SET zero-extended *)
      a := ToSet64(a, line, column); b := ToSet64(b, line, column)
    ELSIF (IsSlicePointer(a.type) OR (a.type = Types.NilType)) & (IsSlicePointer(b.type) OR (b.type = Types.NilType))
          & ((op = Lexer.equal) OR (op = Lexer.notEqual)) THEN
      (* two pointers, or one and NIL, which the checker has found related:
         their addresses compared as longwords *)
    ELSIF (IsProcedureType(a.type) OR (a.type = Types.NilType)) & (IsProcedureType(b.type) OR (b.type = Types.NilType))
          & ((op = Lexer.equal) OR (op = Lexer.notEqual)) THEN
      (* two procedure values, or one and NIL, as longwords *)
    ELSIF ~((a.type = b.type) & IsSliceScalar(a.type)) THEN
      CannotLower("a comparison of ", a, b, line, column); RETURN FALSE
    ELSIF ~((a.type = Types.Char) OR (op = Lexer.equal) OR (op = Lexer.notEqual)) THEN
      Unsupported(line, column, "an ordering of these types"); RETURN FALSE
    END;
    RETURN TRUE
  END PrepareRelation;

  (* CMPx a, b, or TSTx a against zero, for operands not quadwords: of
     integers, or of reals, CMPF, TSTG *)
  PROCEDURE CompareOperands(a, b: Operand);
    VAR cmp: ARRAY 8 OF CHAR;
  BEGIN
    IF IsZero(b) THEN Op("TST", Suffix(a.type), "", cmp); Emit1(cmp, a)
    ELSE Op("CMP", Suffix(a.type), "", cmp); Emit2(cmp, a, b)
    END
  END CompareOperands;

  (* Whether a <op> b compares strings: an array on either side *)
  PROCEDURE IsStringRelation(a, b: Operand): BOOLEAN;
  BEGIN
    RETURN (a.type IS Types.ArrayType) OR (b.type IS Types.ArrayType)
  END IsStringRelation;

  PROCEDURE Relation(op: INTEGER; a, b: Operand; line, column: INTEGER): Operand;
    VAR d: Operand; branch, isFalse: ARRAY 16 OF CHAR;
  BEGIN
    IF IsStringRelation(a, b) THEN a := StringCompare(a, b, line, column); b := Immediate(longword, 0) END;
    IF ~PrepareRelation(op, a, b, line, column) THEN RETURN Dummy() END;
    IF IsQuad(a) THEN RETURN QuadRelation(op, a, b, line, column) END;
    d := NewFlag(a, b, line, column);
    NewLabel(isFalse);
    CompareOperands(a, b);
    FalseBranch(op, IsUnsigned(a.type), branch);
    Instruction1(branch, LabelRef(isFalse));
    SetFlag(d, isFalse);
    Release(a); Release(b);
    RETURN d
  END Relation;

  (* The branch on a bit, op ("BBC", "BBS", or on the low bit "BLBC",
     "BLBS"), and its target: with toTrue, a set bit branches to isTrue,
     otherwise a clear bit to isFalse *)
  PROCEDURE BitBranch(lowBit, toTrue: BOOLEAN; isFalse, isTrue: ARRAY OF CHAR; VAR op, to: ARRAY OF CHAR);
  BEGIN
    IF lowBit THEN COPY("BLB", op) ELSE COPY("BB", op) END;
    IF toTrue THEN AppendChar(op, "S"); COPY(isTrue, to)
    ELSE AppendChar(op, "C"); COPY(isFalse, to)
    END
  END BitBranch;

  (* x IN s, s a SYSTEM.SET64, made ready for In64Branches. BBC takes a
     bit of memory at any position, but of a register only 0..31 (MACRO
     9.2.3, BBC: a larger one is a reserved operand); so s in a register
     pair is shifted right x places by ASHQ, for its low bit to be tested,
     or, for a constant x, the bit is taken from the register holding
     it *)
  PROCEDURE PrepareIn64(VAR x, s: Operand; line, column: INTEGER);
    VAR r: Operand;
  BEGIN
    IF s.kind = immediate THEN s := InRegister(s, line, column) END;
    IF x.kind # immediate THEN
      IF ~IsQuad(x) THEN x := Widen(x, longword, line, column) END;
      IF s.kind = register THEN
        r := NewRegisterBeside(longword, x, s, line, column);
        Instruction2("MNEGL", HalfSpecifier(x, 0), Specifier(r));
        Emit3("ASHQ", r, s, s);
        Release(r)
      END
    END
  END PrepareIn64;

  (* x IN s, s a SYSTEM.SET64 made ready by PrepareIn64, as branches: an x
     not 0..63 to isFalse; then, with toTrue, a set bit to isTrue and a
     clear one falling through, otherwise a clear bit to isFalse and a set
     one falling through. x and s released *)
  PROCEDURE In64Branches(x, s: Operand; isFalse, isTrue: ARRAY OF CHAR; toTrue: BOOLEAN);
    VAR op: ARRAY 8 OF CHAR; to: ARRAY 16 OF CHAR;
  BEGIN
    IF x.kind = immediate THEN
      IF (x.value >= 0) & (x.value <= 63) THEN
        BitBranch(FALSE, toTrue, isFalse, isTrue, op, to);
        IF s.kind = register THEN
          Instruction3(op, Literal(x.value MOD 32), HalfSpecifier(s, SHORT(x.value DIV 32)), LabelRef(to))
        ELSE
          Instruction3(op, Literal(x.value), Specifier(s), LabelRef(to))
        END
      ELSIF ~toTrue THEN Instruction1("BRB", LabelRef(isFalse))
      END
    ELSE
      IF IsQuad(x) THEN Instruction1("TSTL", HalfSpecifier(x, 1)); Instruction1("BNEQ", LabelRef(isFalse)) END;
      Instruction2("CMPL", HalfSpecifier(x, 0), Literal(63));
      Instruction1("BGTRU", LabelRef(isFalse));
      IF s.kind = register THEN
        BitBranch(TRUE, toTrue, isFalse, isTrue, op, to);
        Instruction2(op, Specifier(s), LabelRef(to))
      ELSE
        BitBranch(FALSE, toTrue, isFalse, isTrue, op, to);
        Instruction3(op, HalfSpecifier(x, 0), Specifier(s), LabelRef(to))
      END
    END;
    Release(x); Release(s)
  END In64Branches;

  (* x IN s, s a SYSTEM.SET64: bit x of s, FALSE when x is not 0..63 *)
  PROCEDURE In64(x, s: Operand; line, column: INTEGER): Operand;
    VAR d: Operand; isFalse: ARRAY 16 OF CHAR;
  BEGIN
    PrepareIn64(x, s, line, column);
    d := NewFlag(x, s, line, column);
    IF (x.kind = immediate) & ((x.value < 0) OR (x.value > 63)) THEN
      Release(x); Release(s); RETURN d
    END;
    NewLabel(isFalse);
    In64Branches(x, s, isFalse, "", FALSE);
    SetFlag(d, isFalse);
    RETURN d
  END In64;

  (* x IN s, s a SET, made ready for InBranches *)
  PROCEDURE PrepareIn(VAR x, s: Operand; line, column: INTEGER);
  BEGIN
    IF s.kind = immediate THEN s := InRegister(s, line, column) END;
    s := Fit(s, 1, line, column); (* BBC's base, a byte *)
    IF x.kind # immediate THEN
      IF ~IsQuad(x) THEN x := Widen(x, longword, line, column) END
    END
  END PrepareIn;

  (* x IN s, s a SET made ready by PrepareIn, as branches, as
     In64Branches' for 0..31. x and s released *)
  PROCEDURE InBranches(x, s: Operand; isFalse, isTrue: ARRAY OF CHAR; toTrue: BOOLEAN);
    VAR op: ARRAY 8 OF CHAR; to: ARRAY 16 OF CHAR;
  BEGIN
    IF (x.kind = immediate) & ((x.value < 0) OR (x.value > 31)) THEN
      IF ~toTrue THEN Instruction1("BRB", LabelRef(isFalse)) END
    ELSE
      IF x.kind # immediate THEN
        IF IsQuad(x) THEN Instruction1("TSTL", HalfSpecifier(x, 1)); Instruction1("BNEQ", LabelRef(isFalse)) END;
        Instruction2("CMPL", HalfSpecifier(x, 0), Literal(31));
        Instruction1("BGTRU", LabelRef(isFalse))
      END;
      BitBranch(FALSE, toTrue, isFalse, isTrue, op, to);
      Instruction3(op, HalfSpecifier(x, 0), Specifier(s), LabelRef(to))
    END;
    Release(x); Release(s)
  END InBranches;

  (* x IN s: bit x of s, FALSE when x is not 0..31 *)
  PROCEDURE In(x, s: Operand; line, column: INTEGER): Operand;
    VAR d: Operand; isFalse: ARRAY 16 OF CHAR;
  BEGIN
    IF s.type = Types.Set64 THEN RETURN In64(x, s, line, column) END;
    PrepareIn(x, s, line, column);
    d := NewFlag(x, s, line, column);
    NewLabel(isFalse);
    IF (x.kind = immediate) & ((x.value < 0) OR (x.value > 31)) THEN
      Release(x); Release(s); EmitLabel(isFalse); RETURN d
    END;
    InBranches(x, s, isFalse, "", FALSE);
    SetFlag(d, isFalse);
    RETURN d
  END In;

  PROCEDURE IsLeaf(e: SyntaxTree.ExprNode): BOOLEAN;
    VAR de: SyntaxTree.DesignatorExprNode;
  BEGIN
    IF ConstantEvaluator.IsConstantExpr(e, scope) THEN RETURN TRUE END;
    IF e IS SyntaxTree.DesignatorExprNode THEN
      de := e(SyntaxTree.DesignatorExprNode);
      RETURN ~de.hasParens & (de.designator.selectors = NIL)
    END;
    RETURN FALSE
  END IsLeaf;

  PROCEDURE ^ JumpOn(e: SyntaxTree.ExprNode; label: ARRAY OF CHAR; sense: BOOLEAN);

  (* a & b, a OR b: b only when a does not decide. Before either, every
     register in use goes to the frame, and a pinned one, which cannot, out
     of R0 and R1: a call would move it (FreeR0R1) on one path only, and
     what uses it after the join would find it where it is on the other
     path only. When b is a leaf, a's 0 or 1 is the result unless b's
     replaces it: a's register is held across b, which needs none and
     makes no call. Otherwise e jumps as a condition does (JumpOn), with no
     register held across b, and the result's register is taken only at
     the end, so that an & or OR nested in b holds none either (bug 41). *)
  PROCEDURE ShortCircuit(e: SyntaxTree.BinaryExprNode): Operand;
    VAR a, b, d: Operand; skip, isFalse: ARRAY 16 OF CHAR;
  BEGIN
    SpillAll;
    FreeR0R1(e.line, e.column);
    IF IsLeaf(e.right) THEN
      a := Expression(e.left, NIL);
      IF a.type # Types.Boolean THEN RETURN Dummy() END;
      d := InRegister(a, e.line, e.column);
      d.pinned := TRUE;
      NewLabel(skip);
      IF e.op = Lexer.ampersand THEN EmitBranch("BLBC", d, skip) ELSE EmitBranch("BLBS", d, skip) END;
      b := Expression(e.right, NIL);
      MoveInto(b, d);
      Release(b);
      d.pinned := FALSE
    ELSE
      NewLabel(isFalse); NewLabel(skip);
      JumpOn(e, isFalse, FALSE);
      d := NewRegister(Types.Boolean, e.line, e.column);
      Instruction2("MOVB", Literal(1), Specifier(d));
      Instruction1("BRB", LabelRef(skip));
      EmitLabel(isFalse);
      Emit1("CLRB", d)
    END;
    EmitLabel(skip);
    RETURN d
  END ShortCircuit;

  (* For v IS T: a VAR record parameter's hidden tag, or the tag of the
     block v points to, checked for NIL at v's position, with rec T's
     record; or, with rec NIL, the result itself, when it cannot be
     tested *)
  PROCEDURE TypeTestTag(e: SyntaxTree.BinaryExprNode; VAR rec: Types.RecordType): Operand;
    VAR de: SyntaxTree.DesignatorExprNode; obj: SymbolTable.Object; tag, v: Operand;
  BEGIN
    rec := NIL; tag := NIL;
    IF e.right IS SyntaxTree.DesignatorExprNode THEN
      de := e.right(SyntaxTree.DesignatorExprNode);
      rec := TargetRecord(NamedType(de.designator.qualifier, de.designator.name))
    END;
    IF rec = NIL THEN Unsupported(e.line, e.column, "IS against this type"); RETURN Dummy() END;
    IF (e.left IS SyntaxTree.DesignatorExprNode) & ~e.left(SyntaxTree.DesignatorExprNode).hasParens
       & (e.left(SyntaxTree.DesignatorExprNode).designator.selectors = NIL) THEN
      de := e.left(SyntaxTree.DesignatorExprNode);
      obj := Resolve(de.designator.qualifier, de.designator.name, de.line, de.column);
      IF obj # NIL THEN tag := ParamTag(obj) END
    END;
    IF tag = NIL THEN
      v := Expression(e.left, NIL);
      IF v.standIn THEN rec := NIL; RETURN v END;
      tag := PointerTag(v, FALSE, e.left.line, e.left.column)
    END;
    RETURN tag
  END TypeTestTag;

  (* v IS T, as a BOOLEAN in a register (TagTest) *)
  PROCEDURE TypeTest(e: SyntaxTree.BinaryExprNode): Operand;
    VAR rec: Types.RecordType; tag: Operand;
  BEGIN
    tag := TypeTestTag(e, rec);
    IF rec = NIL THEN RETURN tag END;
    RETURN TagTest(tag, rec, e.line, e.column)
  END TypeTest;

  PROCEDURE Binary(e: SyntaxTree.BinaryExprNode; dest: Operand): Operand;
    VAR a, b, x: Operand; t: Types.Type; op, k: INTEGER;
  BEGIN
    op := e.op;
    IF (op = Lexer.ampersand) OR (op = Lexer.orKeyword) THEN RETURN ShortCircuit(e) END;
    IF op = Lexer.isKeyword THEN RETURN TypeTest(e) END;
    a := Expression(e.left, NIL);
    b := Expression(e.right, NIL);
    IF (op = Lexer.equal) OR (op = Lexer.notEqual) OR (op = Lexer.less) OR (op = Lexer.lessEqual)
       OR (op = Lexer.greater) OR (op = Lexer.greaterEqual) THEN
      RETURN Relation(op, a, b, e.line, e.column)
    ELSIF op = Lexer.inKeyword THEN
      IF ~Types.IsInteger(a.type) OR ~Types.IsSet(b.type) THEN RETURN Dummy() END;
      RETURN In(a, b, e.line, e.column)
    ELSIF Types.IsSet(a.type) & Types.IsSet(b.type) & ((a.type = Types.Set64) OR (b.type = Types.Set64)) THEN
      (* SYSTEM.SET64 (section 14, item 11): each longword as a SET's *)
      a := ToSet64(a, e.line, e.column); b := ToSet64(b, e.line, e.column);
      IF op = Lexer.plus THEN RETURN QuadSet("BIS", TRUE, a, b, dest, e.line, e.column)
      ELSIF op = Lexer.minus THEN RETURN QuadSet("BIC", FALSE, a, b, dest, e.line, e.column)
      ELSIF op = Lexer.slash THEN RETURN QuadSet("XOR", TRUE, a, b, dest, e.line, e.column)
      ELSE RETURN QuadSet("BIC", FALSE, a, Complement64(b, e.line, e.column), dest, e.line, e.column)
      END
    ELSIF (a.type = Types.Set) & (b.type = Types.Set) THEN
      IF op = Lexer.plus THEN RETURN Arithmetic("BIS", TRUE, Types.Set, a, b, dest, e.line, e.column)
      ELSIF op = Lexer.minus THEN RETURN Arithmetic("BIC", FALSE, Types.Set, a, b, dest, e.line, e.column)
      ELSIF op = Lexer.slash THEN RETURN Arithmetic("XOR", TRUE, Types.Set, a, b, dest, e.line, e.column)
      ELSE (* times: a AND NOT (NOT b) *)
        IF b.kind = immediate THEN
          b.bits := -b.bits
        ELSE
          x := Target(Types.Set, b, NIL, NIL, e.line, e.column);
          Emit2("MCOML", b, x); Done(b, x); b := x
        END;
        RETURN Arithmetic("BIC", FALSE, Types.Set, a, b, dest, e.line, e.column)
      END
    ELSIF Types.IsNumeric(a.type) & Types.IsNumeric(b.type)
          & (IsReal(a.type) OR IsReal(b.type) OR (op = Lexer.slash)) THEN
      (* reals (section 14, item 9): LONGREAL when either is, else REAL, as
         on LLVM, "/" of two integers too; ADDF3, SUBG2, DIVF3 and the like *)
      IF (a.type = Types.LongReal) OR (b.type = Types.LongReal) THEN t := Types.LongReal
      ELSE t := Types.Real
      END;
      a := AsReal(a, t, e.line, e.column); b := AsReal(b, t, e.line, e.column);
      IF op = Lexer.plus THEN RETURN Arithmetic("ADD", TRUE, t, a, b, dest, e.line, e.column)
      ELSIF op = Lexer.minus THEN RETURN Arithmetic("SUB", FALSE, t, a, b, dest, e.line, e.column)
      ELSIF op = Lexer.times THEN RETURN Arithmetic("MUL", TRUE, t, a, b, dest, e.line, e.column)
      ELSIF op = Lexer.slash THEN RETURN Arithmetic("DIV", FALSE, t, a, b, dest, e.line, e.column)
      END
    ELSIF Types.IsInteger(a.type) & Types.IsInteger(b.type) THEN
      AdoptConstantType(a, b); AdoptConstantType(b, a);
      t := Types.WiderOf(a.type, b.type);
      a := Widen(a, t, e.line, e.column); b := Widen(b, t, e.line, e.column);
      IF IsCardinal(t) & ((op = Lexer.divKeyword) OR (op = Lexer.modKeyword)) THEN
        RETURN CardDivMod(op = Lexer.divKeyword, t, a, b, e.line, e.column)
      ELSIF Suffix(t) = "Q" THEN
        IF op = Lexer.plus THEN RETURN QuadAddSub(TRUE, t, a, b, dest, e.line, e.column)
        ELSIF op = Lexer.minus THEN RETURN QuadAddSub(FALSE, t, a, b, dest, e.line, e.column)
        ELSIF op = Lexer.times THEN RETURN QuadRuntime("POC_HMUL", t, a, b, e.line, e.column)
        ELSIF ((op = Lexer.divKeyword) OR (op = Lexer.modKeyword)) & (PowerOfTwo(b) >= 0) THEN
          k := PowerOfTwo(b); Release(b);
          RETURN QuadDivModByPowerOfTwo(op = Lexer.divKeyword, FALSE, t, a, k, e.line, e.column)
        ELSIF op = Lexer.divKeyword THEN RETURN QuadRuntime("POC_HDIV", t, a, b, e.line, e.column)
        ELSE RETURN QuadRuntime("POC_HMOD", t, a, b, e.line, e.column)
        END
      ELSIF op = Lexer.plus THEN RETURN Arithmetic("ADD", TRUE, t, a, b, dest, e.line, e.column)
      ELSIF op = Lexer.minus THEN RETURN Arithmetic("SUB", FALSE, t, a, b, dest, e.line, e.column)
      ELSIF op = Lexer.times THEN RETURN Arithmetic("MUL", TRUE, t, a, b, dest, e.line, e.column)
      ELSIF ((op = Lexer.divKeyword) OR (op = Lexer.modKeyword)) & (Suffix(t) = "L") & (PowerOfTwo(b) >= 0) THEN
        k := PowerOfTwo(b); Release(b);
        RETURN LongDivModByPowerOfTwo(op = Lexer.divKeyword, FALSE, t, a, dest, k, e.line, e.column)
      ELSIF op = Lexer.divKeyword THEN RETURN DivMod(TRUE, t, a, b, e.line, e.column)
      ELSIF op = Lexer.modKeyword THEN RETURN DivMod(FALSE, t, a, b, e.line, e.column)
      END
    END;
    CannotLower("an operation on ", a, b, e.line, e.column);
    RETURN Dummy()
  END Binary;

  PROCEDURE Unary(e: SyntaxTree.UnaryExprNode; dest: Operand): Operand;
    VAR v, result: Operand; op: ARRAY 8 OF CHAR;
  BEGIN
    v := Expression(e.operand, NIL);
    IF e.op = Lexer.plus THEN RETURN v
    ELSIF (e.op = Lexer.tilde) & (v.type = Types.Boolean) THEN
      result := Target(Types.Boolean, v, NIL, dest, e.line, e.column);
      IF Same(result, v) THEN Emit2("XORB2", Immediate(Types.Boolean, 1), v)
      ELSE Emit3("XORB3", Immediate(Types.Boolean, 1), v, result)
      END;
      Done(v, result); RETURN result
    ELSIF (e.op = Lexer.minus) & (v.type = Types.Set64) THEN
      RETURN Complement64(v, e.line, e.column)
    ELSIF (e.op = Lexer.minus) & ((v.type = Types.Set) OR Types.IsInteger(v.type) OR IsReal(v.type)) THEN
      result := Target(v.type, v, NIL, dest, e.line, e.column);
      result.type := v.type;
      IF IsQuad(v) THEN (* -(hi:lo): -hi, -lo, then the borrow from the high longword *)
        Instruction2("MNEGL", HalfSpecifier(v, 1), HalfSpecifier(result, 1));
        Instruction2("MNEGL", HalfSpecifier(v, 0), HalfSpecifier(result, 0));
        Instruction2("SBWC", Literal(0), HalfSpecifier(result, 1))
      ELSE
        IF v.type = Types.Set THEN COPY("MCOML", op) ELSE Op("MNEG", Suffix(v.type), "", op) END;
        Emit2(op, v, result)
      END;
      Done(v, result); RETURN result
    END;
    CannotLower("an operation on ", v, NIL, e.line, e.column);
    RETURN Dummy()
  END Unary;

  (* The mask of one constructor element that is not constant: ASHL e, #1
     for e, and for lo..hi the bits of ASHL lo, #-1 (lo and above) not in
     ASHL hi, #-2 (above hi). ASHL's count is a byte, the low one of the
     element: an element outside 0..31 is outside the set anyway
     (Oberon2.pdf leaves it undefined). *)
  PROCEDURE ElementMask(el: SyntaxTree.SetElementNode): Operand;
    VAR lo, hi, above, mask: Operand;
  BEGIN
    lo := Fit(Expression(el.low, NIL), 1, el.line, el.column);
    IF el.high = NIL THEN
      mask := NewRegisterBeside(Types.Set, lo, NIL, el.line, el.column);
      Emit3("ASHL", lo, Immediate(longword, 1), mask);
      Release(lo)
    ELSE
      hi := Fit(Expression(el.high, NIL), 1, el.line, el.column);
      above := NewRegisterBeside(Types.Set, lo, hi, el.line, el.column);
      Emit3("ASHL", hi, Immediate(longword, -2), above);
      Release(hi);
      mask := NewRegisterBeside(Types.Set, lo, above, el.line, el.column);
      Emit3("ASHL", lo, Immediate(longword, -1), mask);
      Release(lo);
      Emit2("BICL2", above, mask);
      Release(above)
    END;
    RETURN mask
  END ElementMask;

  (* ElementMask for a SYSTEM.SET64 constructor, in a register pair: ASHQ
     e, #1 for e, and for lo..hi the bits of -1 shifted lo places not in -2
     shifted hi places, each built by MNEGL on both longwords, a quadword
     constant other than a short literal (0..63) being avoided *)
  PROCEDURE ElementMask64(el: SyntaxTree.SetElementNode): Operand;
    VAR lo, hi, above, mask: Operand; half: INTEGER;

    PROCEDURE MinusOnes(pair: Operand; low: LONGINT);
    BEGIN
      Instruction2("MNEGL", Literal(low), HalfSpecifier(pair, 0));
      Instruction2("MNEGL", Literal(1), HalfSpecifier(pair, 1))
    END MinusOnes;

  BEGIN
    lo := Fit(Expression(el.low, NIL), 1, el.line, el.column);
    IF el.high = NIL THEN
      mask := NewRegisterBeside(Types.Set64, lo, NIL, el.line, el.column);
      Instruction3("ASHQ", Specifier(lo), Literal(1), Specifier(mask));
      Release(lo)
    ELSE
      hi := Fit(Expression(el.high, NIL), 1, el.line, el.column);
      above := NewRegisterBeside(Types.Set64, lo, hi, el.line, el.column);
      MinusOnes(above, 2);
      Instruction3("ASHQ", Specifier(hi), Specifier(above), Specifier(above));
      Release(hi);
      mask := NewRegisterBeside(Types.Set64, lo, above, el.line, el.column);
      MinusOnes(mask, 1);
      Instruction3("ASHQ", Specifier(lo), Specifier(mask), Specifier(mask));
      Release(lo);
      FOR half := 0 TO 1 DO
        Instruction2("BICL2", HalfSpecifier(above, half), HalfSpecifier(mask, half))
      END;
      Release(above)
    END;
    mask.type := Types.Set64;
    RETURN mask
  END ElementMask64;

  (* A SYSTEM.SET64 when a constant element is above 31, as
     SemanticActions.CheckConstantSetElement types it (and
     LLVMCodeGenerator.ConstructorSetType): the constant elements' bits in
     the two longwords of a constant, the others' masks (ElementMask64)
     added by BISL2 on each longword *)
  PROCEDURE IsWideConstructor(e: SyntaxTree.SetExprNode): BOOLEAN;
    VAR el: SyntaxTree.SetElementNode;

    PROCEDURE Above(x: SyntaxTree.ExprNode): BOOLEAN;
      VAR v: Types.Value;
    BEGIN
      IF (x # NIL) & ConstantEvaluator.IsConstantExpr(x, scope) THEN
        v := ConstantEvaluator.Evaluate(x, scope);
        RETURN (v.kind = Types.intValue) & (v.intVal > 31)
      END;
      RETURN FALSE
    END Above;

  BEGIN
    el := e.elements;
    WHILE el # NIL DO
      IF Above(el.low) OR Above(el.high) THEN RETURN TRUE END;
      el := el.next
    END;
    RETURN FALSE
  END IsWideConstructor;

  PROCEDURE SetConstructor(e: SyntaxTree.SetExprNode; dest: Operand): Operand;
    VAR el: SyntaxTree.SetElementNode; acc, mask, constant: Operand; bits, bitsHigh: SET; lo, hi, i: LONGINT;
        v: Types.Value; wide: BOOLEAN; t: Types.Type; from: OperandSpecifier; half: INTEGER;
  BEGIN
    bits := {}; bitsHigh := {}; acc := NIL;
    wide := IsWideConstructor(e);
    IF wide THEN t := Types.Set64 ELSE t := Types.Set END;
    el := e.elements;
    WHILE el # NIL DO
      IF ConstantEvaluator.IsConstantExpr(el.low, scope)
         & ((el.high = NIL) OR ConstantEvaluator.IsConstantExpr(el.high, scope)) THEN
        v := ConstantEvaluator.Evaluate(el.low, scope); lo := v.intVal; hi := lo;
        IF el.high # NIL THEN v := ConstantEvaluator.Evaluate(el.high, scope); hi := v.intVal END;
        (* 0..63, or SemanticActions has said so *)
        IF lo < 0 THEN lo := 0 END;
        IF hi > 63 THEN hi := 63 END;
        FOR i := lo TO hi DO
          IF i < 32 THEN INCL(bits, SHORT(i)) ELSE INCL(bitsHigh, SHORT(i - 32)) END
        END
      ELSIF wide THEN
        mask := ElementMask64(el);
        IF acc = NIL THEN acc := mask
        ELSE
          FOR half := 0 TO 1 DO
            Instruction2("BISL2", HalfSpecifier(mask, half), HalfSpecifier(acc, half))
          END;
          Release(mask)
        END
      ELSE
        mask := ElementMask(el);
        IF acc = NIL THEN acc := mask
        ELSE Emit2("BISL2", mask, acc); Release(mask)
        END
      END;
      el := el.next
    END;
    constant := Immediate(t, 0); constant.bits := bits; constant.bitsHigh := bitsHigh;
    IF acc = NIL THEN RETURN constant END;
    acc.type := t;
    IF wide THEN
      FOR half := 0 TO 1 DO
        from := HalfSpecifier(constant, half);
        IF ~IsHexZero(from) THEN Instruction2("BISL2", from, HalfSpecifier(acc, half)) END
      END
    ELSIF bits # {} THEN
      Emit2("BISL2", constant, acc)
    END;
    RETURN acc
  END SetConstructor;

  (* ---- Predeclared procedures (step 7) ----

     The slice's (section 1): ABS, ODD, CHR, ORD, CAP, LEN, INC, DEC, COPY
     and HALT (step 7), and INCL, EXCL, SHORT, LONG and ASH (step 7b,
     added with the user 2026-10-08). A call whose value is constant has been folded by
     ConstantEvaluator (Expression), LEN of a fixed array among them, so
     what comes here has a variable argument. *)

  (* ABS(x), x an integer or a real: x, negated when the move or the test
     sets N. MNEG of the most negative integer is that value, as poc's
     wrapping arithmetic promises (language-extensions.md, "Overflow,
     division and reals"); a HUGEINT tests its high longword and is negated
     as -x is (Unary) *)
  PROCEDURE Abs(v, dest: Operand; line, column: INTEGER): Operand;
    VAR result: Operand; s: CHAR; op: ARRAY 8 OF CHAR; done: ARRAY 16 OF CHAR;
  BEGIN
    IF ~Types.IsNumeric(v.type) THEN RETURN Dummy()
    ELSIF IsCardinal(v.type) THEN RETURN v (* section 20, proposal 6 *)
    END;
    s := Suffix(v.type);
    result := Target(v.type, v, NIL, dest, line, column);
    result.type := v.type;
    NewLabel(done);
    IF s = "Q" THEN
      MoveInto(v, result);
      Instruction1("TSTL", HalfSpecifier(result, 1));
      Instruction1("BGEQ", LabelRef(done));
      Instruction2("MNEGL", HalfSpecifier(result, 1), HalfSpecifier(result, 1));
      Instruction2("MNEGL", HalfSpecifier(result, 0), HalfSpecifier(result, 0));
      Instruction2("SBWC", Literal(0), HalfSpecifier(result, 1))
    ELSE
      IF Same(v, result) THEN Op("TST", s, "", op); Emit1(op, result)
      ELSE MoveInto(v, result) (* MOVx sets N as x is negative *)
      END;
      Instruction1("BGEQ", LabelRef(done));
      Op("MNEG", s, "", op); Instruction2(op, Specifier(result), Specifier(result))
    END;
    EmitLabel(done);
    Done(v, result);
    RETURN result
  END Abs;

  (* ODD(x), x an integer: its low bit, as a BOOLEAN byte, BICB3 #^XFE of
     the low byte of x (a HUGEINT's low longword's). A location is read as
     a byte where it is, the VAX being little-endian, except an element in
     index mode, which is scaled by the instruction's size (Fit) *)
  PROCEDURE Odd(v, dest: Operand; line, column: INTEGER): Operand;
    VAR result, low: Operand;
  BEGIN
    IF IsQuad(v) & (v.kind = register) THEN low := LowHalf(v) ELSE low := v END;
    low := Fit(low, 1, line, column);
    IF (low = v) & (v.kind = register) THEN result := v (* its low byte *)
    ELSE result := Target(Types.Boolean, low, NIL, dest, line, column)
    END;
    Emit3("BICB3", Immediate(Types.Char, 254), low, result);
    result.type := Types.Boolean;
    IF low # v THEN Done(low, result) END;
    Done(v, result);
    RETURN result
  END Odd;

  (* CHR(x), x an integer: its low byte, by CVTxB (CVTLB of a HUGEINT's low
     longword), whose overflow sets V and nothing else, the trap being off
     (section 7); a SHORTINT is retyped. With -range-checks an x outside
     0..255 traps first (code 14, at CHR's own position, as on LLVM): a
     SHORTINT when negative, a wider integer by an unsigned compare with
     255, a HUGEINT also when its high longword is not zero *)
  PROCEDURE Chr(v, dest: Operand; line, column: INTEGER): Operand;
    VAR result, low: Operand; s: CHAR; op: ARRAY 8 OF CHAR; ok, trap: ARRAY 16 OF CHAR;
  BEGIN
    s := Suffix(v.type);
    IF rangeChecks THEN
      NewLabel(ok);
      IF (s = "B") & IsCardinal(v.type) THEN
        (* a CARD8 always fits (section 20, proposal 6) *)
      ELSIF s = "B" THEN
        Emit1("TSTB", v); Instruction1("BGEQ", LabelRef(ok))
      ELSIF s = "Q" THEN
        NewLabel(trap);
        Instruction1("TSTL", HalfSpecifier(v, 1)); Instruction1("BNEQ", LabelRef(trap));
        Emit2("CMPL", LowHalf(v), Immediate(longword, 255)); Instruction1("BLEQU", LabelRef(ok));
        EmitLabel(trap)
      ELSE
        Op("CMP", s, "", op); Emit2(op, v, Immediate(v.type, 255)); Instruction1("BLEQU", LabelRef(ok))
      END;
      IF ~((s = "B") & IsCardinal(v.type)) THEN Trap(14 + messageWord, line, column) END;
      EmitLabel(ok)
    END;
    IF s = "B" THEN v.type := Types.Char; RETURN v END;
    IF s = "Q" THEN low := LowHalf(v); s := "L" ELSE low := v END;
    result := Target(Types.Char, low, NIL, dest, line, column);
    COPY("CVT", op); AppendChar(op, s); AppendChar(op, "B"); Emit2(op, low, result);
    result.type := Types.Char;
    Done(v, result);
    RETURN result
  END Chr;

  (* ORD(x): a CHAR zero-extended to an INTEGER, MOVZBW; a SET's low word,
     CVTLW, as LLVM truncates it (INTEGER being 16 bits under -O2, the VAX
     target's model); a SYSTEM.SET64's 64 bits as a HUGEINT
     (PredeclaredProcedures.CheckOrd) *)
  PROCEDURE Ord(v, dest: Operand; line, column: INTEGER): Operand;
    VAR result: Operand;
  BEGIN
    IF v.type = Types.Set64 THEN
      result := Target(Types.Set64, v, NIL, dest, line, column);
      result.type := Types.Set64; MoveInto(v, result);
      result.type := Types.HugeInt;
      Done(v, result);
      RETURN result
    END;
    result := Target(Types.Integer, v, NIL, dest, line, column);
    (* INTEGER is a word under -O2, a longword under -OC *)
    IF v.type = Types.Char THEN
      IF Suffix(Types.Integer) = "W" THEN Emit2("MOVZBW", v, result) ELSE Emit2("MOVZBL", v, result) END
    ELSIF v.type = Types.Set THEN
      IF Suffix(Types.Integer) = "W" THEN Emit2("CVTLW", v, result) ELSE Emit2("MOVL", v, result) END
    ELSE Unsupported(line, column, "ORD of this type"); RETURN Dummy()
    END;
    result.type := Types.Integer;
    Done(v, result);
    RETURN result
  END Ord;

  (* CAP(x), x a CHAR: x less 32 when it is "a" to "z" (97 to 122), as on
     LLVM; the compares are unsigned, as for every CHAR *)
  PROCEDURE Cap(v, dest: Operand; line, column: INTEGER): Operand;
    VAR result: Operand; done: ARRAY 16 OF CHAR;
  BEGIN
    result := Target(Types.Char, v, NIL, dest, line, column);
    result.type := Types.Char;
    MoveInto(v, result);
    NewLabel(done);
    Emit2("CMPB", result, Immediate(Types.Char, 97)); Instruction1("BLSSU", LabelRef(done));
    Emit2("CMPB", result, Immediate(Types.Char, 122)); Instruction1("BGTRU", LabelRef(done));
    Emit2("SUBB2", Immediate(Types.Char, 32), result);
    EmitLabel(done);
    Done(v, result);
    RETURN result
  END Cap;

  (* n, an integer, as one of type t, the variable's of INC or DEC: a
     constant wrapped to t's width; a narrower value sign-extended; a wider
     one's low bytes, CVTxy (a HUGEINT's low longword), so that v := v + n
     wraps at v's width as all integer arithmetic does *)
  PROCEDURE AsAmount(n: Operand; t: Types.Type; line, column: INTEGER): Operand;
    VAR r, low: Operand; size, value: LONGINT; s, d: CHAR; op: ARRAY 8 OF CHAR;
  BEGIN
    s := Suffix(n.type); d := Suffix(t);
    IF n.kind = immediate THEN
      value := n.value; size := VaxTypes.Size(t);
      IF size = 1 THEN value := (value + 128) MOD 256 - 128
      ELSIF size = 2 THEN value := (value + 32768) MOD 65536 - 32768
      ELSIF size = 4 THEN value := (value + 2147483647 + 1) MOD two32 - 2147483647 - 1
      END;
      RETURN Immediate(t, value)
    ELSIF VaxTypes.Size(n.type) <= VaxTypes.Size(t) THEN
      RETURN Widen(n, t, line, column)
    END;
    IF s = "Q" THEN low := LowHalf(n); s := "L" ELSE low := n END;
    r := NewRegisterBeside(t, n, NIL, line, column);
    IF s = d THEN COPY("MOVL", op) (* a HUGEINT's low longword for a LONGINT *)
    ELSE COPY("CVT", op); AppendChar(op, s); AppendChar(op, d)
    END;
    Emit2(op, low, r);
    Release(n);
    RETURN r
  END AsAmount;

  (* INC(v, n) and DEC(v, n), n 1 when left out: v := v + n, v - n, at v's
     width, in place, as an assignment's last operation is (Arithmetic: INCx
     and DECx for 1; ADDL2/ADWC, SUBL2/SBWC for a HUGEINT) *)
  PROCEDURE IncDec(inc: BOOLEAN; args: SyntaxTree.ExprNode; line, column: INTEGER);
    VAR de: SyntaxTree.DesignatorExprNode; obj: SymbolTable.Object; target, amount, result: Operand;
        base: ARRAY 4 OF CHAR;
  BEGIN
    IF ~(args IS SyntaxTree.DesignatorExprNode) THEN RETURN END;
    de := args(SyntaxTree.DesignatorExprNode);
    obj := Resolve(de.designator.qualifier, de.designator.name, args.line, args.column);
    IF (obj = NIL) OR (obj.class # SymbolTable.varClass) THEN RETURN END;
    target := Locate(de.designator, obj, args.line, args.column);
    IF args.next = NIL THEN amount := Immediate(target.type, 1)
    ELSE amount := AsAmount(Expression(args.next, NIL), target.type, line, column)
    END;
    IF IsQuad(target) THEN
      result := QuadAddSub(inc, target.type, target, amount, target, line, column)
    ELSE
      IF inc THEN COPY("ADD", base) ELSE COPY("SUB", base) END;
      result := Arithmetic(base, inc, target.type, target, amount, target, line, column)
    END;
    Release(target)
  END IncDec;

  PROCEDURE ^ CopyBytes(size: LONGINT; src, dst: OperandSpecifier);

  (* COPY from the array at from into the one at to, either longer than
     maxMove, m the most characters it may copy, LEN(v) - 1 or LEN(x) if
     less, an operand's text (#n, or a slot of the frame): the 0X found by LOCC in pieces, R2 the bytes left to search, R1
     where the next piece starts; then its n characters moved by MOVC3 in
     pieces, the bytes left to move on the stack, as MOVC3 overwrites
     R0-R5; then 0X where the last piece left R3 *)
  PROCEDURE CopyLong(from, to, m: OperandSpecifier);
    VAR search, piece, found, move, part: ARRAY 16 OF CHAR;
  BEGIN
    NewLabel(search); NewLabel(piece); NewLabel(found); NewLabel(move); NewLabel(part);
    Instruction2("MOVAB", from, Reg(1));
    Instruction2("MOVL", m, Reg(2));
    EmitLabel(search);
    Instruction2("MOVL", Reg(2), Reg(3));
    Instruction2("CMPL", Reg(3), Literal(maxMove));
    Instruction1("BLEQU", LabelRef(piece));
    Instruction2("MOVL", Literal(maxMove), Reg(3));
    EmitLabel(piece);
    Instruction3("LOCC", Literal(0), Reg(3), DeferredReg(1));
    Instruction1("BNEQ", LabelRef(found));
    Instruction2("SUBL2", Reg(3), Reg(2));
    Instruction1("BNEQ", LabelRef(search));
    EmitLabel(found);
    Instruction2("MOVAB", from, Reg(0));
    Instruction3("SUBL3", Reg(0), Reg(1), Pushed());
    Instruction2("MOVAB", from, Reg(1));
    Instruction2("MOVAB", to, Reg(3));
    EmitLabel(move);
    Instruction2("MOVL", DeferredReg(VaxInstructions.sp), Reg(0));
    Instruction2("CMPL", Reg(0), Literal(maxMove));
    Instruction1("BLEQU", LabelRef(part));
    Instruction2("MOVL", Literal(maxMove), Reg(0));
    EmitLabel(part);
    Instruction2("SUBL2", Reg(0), DeferredReg(VaxInstructions.sp));
    Instruction3("MOVC3", Reg(0), DeferredReg(1), DeferredReg(3));
    Instruction1("TSTL", DeferredReg(VaxInstructions.sp));
    Instruction1("BNEQ", LabelRef(move));
    Instruction2("ADDL2", Literal(4), Reg(VaxInstructions.sp));
    Instruction1("CLRB", DeferredReg(3));
    used := used + {2 .. 5}
  END CopyLong;

  (* The bytes counted at count (an operand's text, a longword) moved from
     the address at src to the one at dst (operands' texts holding the
     addresses), by MOVC3 in pieces of at most maxMove bytes, the bytes
     left on the stack, since MOVC3 overwrites R0-R5 (section 14) *)
  PROCEDURE MoveCounted(count, src, dst: OperandSpecifier);
    VAR move, part: ARRAY 16 OF CHAR;
  BEGIN
    NewLabel(move); NewLabel(part);
    Instruction1("PUSHL", count);
    Instruction2("MOVL", src, Reg(1));
    Instruction2("MOVL", dst, Reg(3));
    EmitLabel(move);
    Instruction2("MOVL", DeferredReg(VaxInstructions.sp), Reg(0));
    Instruction2("CMPL", Reg(0), Literal(maxMove));
    Instruction1("BLEQU", LabelRef(part));
    Instruction2("MOVL", Literal(maxMove), Reg(0));
    EmitLabel(part);
    Instruction2("SUBL2", Reg(0), DeferredReg(VaxInstructions.sp));
    Instruction3("MOVC3", Reg(0), DeferredReg(1), DeferredReg(3));
    Instruction1("TSTL", DeferredReg(VaxInstructions.sp));
    Instruction1("BNEQ", LabelRef(move));
    Instruction2("ADDL2", Literal(4), Reg(VaxInstructions.sp));
    used := used + {2 .. 5}
  END MoveCounted;

  (* COPY(x, v), v a fixed CHAR array: x's characters up to its first 0X,
     at most LEN(v) - 1 of them, then 0X (Oberon2.pdf 10.3); the bytes of v
     after it are left as they were. Its n characters are one MOVC5 #n, x,
     #0, #n+1, v: the n bytes, then one zero. For a string constant n is
     known; for an array it is counted first, by LOCC #0, which leaves in R0
     the bytes from the 0X on (0 if there is none), then limited to
     LEN(v) - 1. LOCC and MOVC5 overwrite R0-R5 (MACRO), so the registers
     in use are spilled first, and an address held in a register (an
     element, or a field through a parameter) is moved to the frame and
     used from there, @n(FP). Their lengths are words, so a longer x or v
     is done in pieces of at most 65535 bytes (CopyLong; decided with the
     user 2026-10-08). *)
  PROCEDURE Copy(args: SyntaxTree.ExprNode; line, column: INTEGER);
    VAR de: SyntaxTree.DesignatorExprNode; obj: SymbolTable.Object; x, v: Operand; lenX, lenV, n: LONGINT;
        limit: ARRAY 16 OF CHAR;

    (* x where MOVC5 can name it after registers change: its address in a
       slot of the frame, deferred, when it is reached through a register *)
    PROCEDURE Settled(x: Operand): Operand;
      VAR s: INTEGER; held: Operand;
    BEGIN
      IF (x.kind # memory) OR (x.baseOp = NIL) & (x.index = NIL) THEN RETURN x END;
      s := AllocateSlots(1);
      held := NewOperand(memory, x.type);
      held.offset := SlotOffset(s, 1); held.slot := s; held.slots := 1;
      IF (x.baseOp # NIL) & (x.offset = 0) & (x.index = NIL) THEN Emit2("MOVL", x.baseOp, held) (* the address itself *)
      ELSE AddressOf(x, held)
      END;
      held.lens := x.lens;
      Release(x);
      held.deferred := TRUE; held.onAP := FALSE;
      RETURN held
    END Settled;

    (* COPY(x, v), x or v an open array (section 14): the most characters
       it may copy, the smaller of LEN(x) and LEN(v) - 1, found at run time
       into a slot of the frame, then CopyLong, whatever the lengths *)
    PROCEDURE CopyOpen(x, v: Operand);
      VAR m: Operand; s: INTEGER;
    BEGIN
      x := Settled(x); v := Settled(v);
      SpillAll;
      s := AllocateSlots(1);
      m := NewOperand(memory, longword); m.offset := SlotOffset(s, 1); m.slot := s; m.slots := 1;
      ArrayLength(x, m);
      IF v.lens # NIL THEN Instruction3("SUBL3", Literal(1), Specifier(LengthOf(v, 0)), Reg(1))
      ELSE Instruction2("MOVL", Literal(v.type(Types.ArrayType).length - 1), Reg(1))
      END;
      NewLabel(limit);
      Instruction2("CMPL", Specifier(m), Reg(1));
      Instruction1("BLEQU", LabelRef(limit));
      Instruction2("MOVL", Reg(1), Specifier(m));
      EmitLabel(limit);
      CopyLong(Specifier(x), Specifier(v), Specifier(m));
      Release(m); Release(x); Release(v)
    END CopyOpen;

  BEGIN
    IF (args.next = NIL) OR ~(args.next IS SyntaxTree.DesignatorExprNode) THEN RETURN END;
    de := args.next(SyntaxTree.DesignatorExprNode);
    obj := Resolve(de.designator.qualifier, de.designator.name, de.line, de.column);
    IF (obj = NIL) OR (obj.class # SymbolTable.varClass) THEN RETURN END;
    v := Locate(de.designator, obj, de.line, de.column);
    IF ~(v.type IS Types.ArrayType) THEN Release(v); RETURN END;
    IF v.lens # NIL THEN
      IF ConstantEvaluator.IsConstantExpr(args, scope) THEN x := StringArgument(args, 0) ELSE x := Expression(args, NIL) END;
      IF x.type IS Types.ArrayType THEN CopyOpen(x, v) ELSE Release(x); Release(v) END;
      RETURN
    END;
    lenV := v.type(Types.ArrayType).length;
    IF ConstantEvaluator.IsConstantExpr(args, scope) THEN
      x := StringArgument(args, 0);
      IF ~(x.type IS Types.ArrayType) THEN Release(v); RETURN END;
      n := x.type(Types.ArrayType).length - 1;
      IF n > lenV - 1 THEN n := lenV - 1 END;
      SpillAll;
      IF n + 1 > maxMove THEN (* the n characters in pieces, then 0X where the last left R3 *)
        CopyBytes(n, Specifier(x), Specifier(v)); Instruction1("CLRB", DeferredReg(3))
      ELSE
        Instruction5("MOVC5", Literal(n), Specifier(x), Literal(0), Literal(n + 1), Specifier(v))
      END
    ELSE
      x := Expression(args, NIL);
      IF ~(x.type IS Types.ArrayType) THEN Release(x); Release(v); RETURN END;
      IF x.lens # NIL THEN CopyOpen(x, v); RETURN END;
      lenX := x.type(Types.ArrayType).length;
      x := Settled(x); v := Settled(v);
      SpillAll;
      IF (lenX > maxMove) OR (lenV > maxMove) THEN
        IF lenX < lenV - 1 THEN CopyLong(Specifier(x), Specifier(v), Literal(lenX))
        ELSE CopyLong(Specifier(x), Specifier(v), Literal(lenV - 1))
        END;
        Release(x); Release(v);
        RETURN
      END;
      NewLabel(limit);
      Instruction3("LOCC", Literal(0), Literal(lenX), Specifier(x));
      Instruction3("SUBL3", Reg(0), Literal(lenX), Reg(0));
      Instruction2("CMPL", Reg(0), Literal(lenV - 1));
      Instruction1("BLEQU", LabelRef(limit));
      Instruction2("MOVL", Literal(lenV - 1), Reg(0));
      EmitLabel(limit);
      Instruction3("ADDL3", Literal(1), Reg(0), Reg(1));
      Instruction5("MOVC5", Reg(0), Specifier(x), Literal(0), Reg(1), Specifier(v))
    END;
    used := used + {2 .. 5};
    Release(x); Release(v)
  END Copy;

  (* ASSERT(x) and ASSERT(x, n), n a constant 0 to 255
     (PredeclaredProcedures.CheckAssert): x, then, when it is FALSE, trap 10
     at the statement, as on LLVM, n + 1 in the code's high word for the
     message "assertion failed (n)" (messageWord) *)
  PROCEDURE Assert(args: SyntaxTree.ExprNode; line, column: INTEGER);
    VAR v: Types.Value; code: LONGINT; ok: ARRAY 16 OF CHAR;
  BEGIN
    code := 10;
    IF args.next # NIL THEN
      v := ConstantEvaluator.Evaluate(args.next, scope);
      code := code + (v.intVal + 1) * messageWord
    END;
    NewLabel(ok); JumpOn(args, ok, TRUE); Trap(code, line, column); EmitLabel(ok)
  END Assert;

  (* HALT(n), n a constant 0 to 255 (PredeclaredProcedures.CheckHalt): a
     call of poc's runtime, POC_HALT(n), by CALLS, which ends the program
     with n as its status (the routine, and what VMS sees, are Phase 16's,
     as POC_TRAP's are, section 9) *)
  PROCEDURE Halt(args: SyntaxTree.ExprNode);
    VAR v: Types.Value;
  BEGIN
    v := ConstantEvaluator.Evaluate(args, scope);
    Instruction1("PUSHL", Literal(v.intVal));
    Instruction2("CALLS", Literal(1), ExternalRef("POC_HALT"));
    AddExternal("POC_HALT")
  END Halt;

  (* INCL(v, x) and EXCL(v, x), v a SET: v := v + {x}, v - {x}, in place,
     BISL2 or BICL2 of x's mask: a constant's, or ASHL x, #1's, as a set
     constructor's element (ElementMask), so that an x outside 0..31, which
     Oberon2.pdf leaves undefined, leaves v as it was. A SYSTEM.SET64 v
     (InclExcl64) takes BISL2 or BICL2 of a constant's bit on the longword
     holding it, or of ASHQ x, #1 on each longword *)
  PROCEDURE InclExcl64(include: BOOLEAN; target: Operand; e: SyntaxTree.ExprNode; line, column: INTEGER);
    VAR x, mask: Operand; v: Types.Value; op: ARRAY 8 OF CHAR; half: INTEGER;
  BEGIN
    IF include THEN COPY("BISL2", op) ELSE COPY("BICL2", op) END;
    IF ConstantEvaluator.IsConstantExpr(e, scope) THEN
      v := ConstantEvaluator.Evaluate(e, scope);
      IF (v.intVal >= 0) & (v.intVal <= 63) THEN
        mask := Immediate(Types.Set, 0); mask.bits := {SHORT(v.intVal MOD 32)};
        Instruction2(op, Specifier(mask), HalfSpecifier(target, SHORT(v.intVal DIV 32)))
      END
    ELSE
      x := Fit(Expression(e, NIL), 1, line, column);
      mask := NewRegisterBeside(Types.Set64, x, target, line, column);
      Instruction3("ASHQ", Specifier(x), Literal(1), Specifier(mask));
      Release(x);
      FOR half := 0 TO 1 DO
        Instruction2(op, HalfSpecifier(mask, half), HalfSpecifier(target, half))
      END;
      Release(mask)
    END;
    Release(target)
  END InclExcl64;

  PROCEDURE InclExcl(include: BOOLEAN; args: SyntaxTree.ExprNode; line, column: INTEGER);
    VAR de: SyntaxTree.DesignatorExprNode; obj: SymbolTable.Object; target, x, mask: Operand;
        v: Types.Value;
  BEGIN
    IF ~(args IS SyntaxTree.DesignatorExprNode) OR (args.next = NIL) THEN RETURN END;
    de := args(SyntaxTree.DesignatorExprNode);
    obj := Resolve(de.designator.qualifier, de.designator.name, args.line, args.column);
    IF (obj = NIL) OR (obj.class # SymbolTable.varClass) THEN RETURN END;
    target := Locate(de.designator, obj, args.line, args.column);
    IF target.type = Types.Set64 THEN InclExcl64(include, target, args.next, line, column); RETURN END;
    IF ConstantEvaluator.IsConstantExpr(args.next, scope) THEN
      (* 0..31, or PredeclaredProcedures has said so *)
      v := ConstantEvaluator.Evaluate(args.next, scope);
      mask := Immediate(Types.Set, 0); mask.bits := {SHORT(v.intVal)}
    ELSE
      x := Fit(Expression(args.next, NIL), 1, line, column);
      mask := NewRegisterBeside(Types.Set, x, target, line, column);
      Emit3("ASHL", x, Immediate(longword, 1), mask);
      Release(x)
    END;
    IF include THEN Emit2("BISL2", mask, target) ELSE Emit2("BICL2", mask, target) END;
    Release(mask); Release(target)
  END InclExcl;

  (* LONG(x), x an integer: x sign-extended to the next wider type, as
     PredeclaredProcedures.CheckLong types it (a HUGEINT stays one) *)
  PROCEDURE Long(v, dest: Operand; line, column: INTEGER): Operand;
    VAR t: Types.Type; result: Operand;
  BEGIN
    IF v.type = Types.Real THEN t := Types.LongReal (* CVTFG *)
    ELSIF Types.LongShortByWidth(v.type) THEN t := Types.LongerInteger(v.type)
    ELSIF v.type = Types.ShortInt THEN t := Types.Integer
    ELSE t := Types.LongInt
    END;
    result := Target(t, v, NIL, dest, line, column);
    result.type := t;
    MoveInto(v, result);
    Done(v, result);
    RETURN result
  END Long;

  (* SHORT(x), x an integer: its low bytes as the next narrower type, as
     PredeclaredProcedures.CheckShort types it: CVTLW or CVTWB, or a
     HUGEINT's low longword; an INT8's, a move. With -range-checks an x that does not fit
     traps first (code 14, at SHORT's own position, as on LLVM): CVT sets
     V when the value does not fit (MACRO 9-16); a HUGEINT fits when its
     high longword is its low one's sign, 0 or -1. A LONGREAL x is a REAL
     by CVTGF, rounded, never checked, as on LLVM: a value too large for
     F_floating is the hardware's floating overflow (section 14, item 9).
     A CARD fits when it is at most the narrower type's MAX, compared
     unsigned, CVT's V being the signed test, and a CARD64 when its high
     longword is 0 (section 20, proposal 6) *)
  PROCEDURE Short(v, dest: Operand; line, column: INTEGER): Operand;
    VAR t: Types.Type; result: Operand; d: CHAR; op: ARRAY 8 OF CHAR; ok, negative, bad: ARRAY 16 OF CHAR;
        hi: OperandSpecifier;
  BEGIN
    IF v.type = Types.LongReal THEN
      result := Target(Types.Real, v, NIL, dest, line, column);
      Emit2("CVTGF", v, result);
      Done(v, result);
      result.type := Types.Real;
      RETURN result
    END;
    IF Types.LongShortByWidth(v.type) THEN t := Types.ShorterInteger(v.type)
    ELSIF v.type = Types.LongInt THEN t := Types.Integer
    ELSE t := Types.ShortInt
    END;
    d := Suffix(t);
    IF IsQuad(v) & IsCardinal(v.type) THEN
      IF rangeChecks THEN
        NewLabel(ok);
        hi := HalfSpecifier(v, 1);
        Instruction1("TSTL", hi); Instruction1("BEQL", LabelRef(ok));
        Trap(14, line, column);
        EmitLabel(ok)
      END;
      IF (dest # NIL) & (Suffix(dest.type) = d) THEN result := dest
      ELSE result := NewRegisterBeside(t, v, NIL, line, column)
      END;
      Emit2("MOVL", LowHalf(v), result);
      Release(v)
    ELSIF IsQuad(v) THEN
      IF rangeChecks THEN
        NewLabel(ok); NewLabel(negative); NewLabel(bad);
        hi := HalfSpecifier(v, 1);
        Emit1("TSTL", LowHalf(v)); Instruction1("BLSS", LabelRef(negative));
        Instruction1("TSTL", hi); Instruction1("BEQL", LabelRef(ok)); Instruction1("BRB", LabelRef(bad));
        EmitLabel(negative);
        Instruction2("CMPL", hi, Literal(-1)); Instruction1("BEQL", LabelRef(ok));
        EmitLabel(bad);
        Trap(14, line, column);
        EmitLabel(ok)
      END;
      (* a new register, not v's low one, which Release would free with
         v's pair *)
      IF (dest # NIL) & (Suffix(dest.type) = d) THEN result := dest
      ELSE result := NewRegisterBeside(t, v, NIL, line, column)
      END;
      Emit2("MOVL", LowHalf(v), result);
      Release(v)
    ELSIF Suffix(v.type) = d THEN
      (* SHORT of an INT8, which has no narrower type, is an INT8 again
         (voc's rule): the same value, which always fits, so a move, since
         there is no CVTBB *)
      result := Target(t, v, NIL, dest, line, column);
      COPY("MOV", op); AppendChar(op, d);
      Emit2(op, v, result);
      Done(v, result)
    ELSIF IsCardinal(v.type) THEN
      IF rangeChecks THEN
        NewLabel(ok);
        Op("CMP", Suffix(v.type), "", op);
        IF d = "B" THEN Emit2(op, v, Immediate(v.type, 255)) ELSE Emit2(op, v, Immediate(v.type, 65535)) END;
        Instruction1("BLEQU", LabelRef(ok));
        Trap(14, line, column);
        EmitLabel(ok)
      END;
      result := Target(t, v, NIL, dest, line, column);
      COPY("CVT", op); AppendChar(op, Suffix(v.type)); AppendChar(op, d);
      Emit2(op, v, result);
      Done(v, result)
    ELSE
      result := Target(t, v, NIL, dest, line, column);
      COPY("CVT", op); AppendChar(op, Suffix(v.type)); AppendChar(op, d);
      Emit2(op, v, result);
      IF rangeChecks THEN
        NewLabel(ok);
        Instruction1("BVC", LabelRef(ok));
        Trap(14, line, column);
        EmitLabel(ok)
      END;
      Done(v, result)
    END;
    result.type := t;
    RETURN result
  END Short;

  (* n, a shift count, as the byte count ASHL and ASHQ take, while x stays
     where it is: a constant limited to -64..64, which shifts any value as
     far as any larger count does; a SHORTINT as it is; anything wider in a
     register of its own, limited to -64..64 at run time (a HUGEINT by its
     high longword first). A CARD count is never negative (section 20,
     proposal 5): zero-extended, and limited to 64 by unsigned compares *)
  PROCEDURE ShiftCount(n, x: Operand; line, column: INTEGER): Operand;
    VAR count: Operand; c: LONGINT; big, small, positive, done: ARRAY 16 OF CHAR;
        hi, cnt: OperandSpecifier;
  BEGIN
    IF n.kind = immediate THEN
      c := n.value;
      IF IsCardinal(n.type) & (c < 0) THEN c := 64 (* a CARD64 above MAX(HUGEINT) *)
      ELSIF c > 64 THEN c := 64
      ELSIF c < -64 THEN c := -64
      END;
      count := Immediate(Types.ShortInt, c)
    ELSIF (Suffix(n.type) = "B") & ~IsCardinal(n.type) THEN
      count := n
    ELSE
      count := NewRegisterBeside(longword, n, x, line, column);
      cnt := Specifier(count);
      NewLabel(big); NewLabel(small); NewLabel(done);
      IF IsCardinal(n.type) THEN
        IF IsQuad(n) THEN
          hi := HalfSpecifier(n, 1);
          Emit2("MOVL", LowHalf(n), count);
          Instruction1("TSTL", hi); Instruction1("BNEQ", LabelRef(big))
        ELSE
          MoveInto(n, count)
        END;
        Instruction2("CMPL", cnt, Literal(64)); Instruction1("BLEQU", LabelRef(done));
        Instruction1("BRB", LabelRef(big))
      ELSIF IsQuad(n) THEN
        NewLabel(positive);
        hi := HalfSpecifier(n, 1);
        Emit2("MOVL", LowHalf(n), count);
        Instruction1("TSTL", hi); Instruction1("BEQL", LabelRef(positive)); Instruction1("BGTR", LabelRef(big));
        Instruction2("CMPL", hi, Literal(-1)); Instruction1("BNEQ", LabelRef(small));
        Instruction2("CMPL", cnt, Literal(-64)); Instruction1("BGEQU", LabelRef(done));
        Instruction1("BRB", LabelRef(small));
        EmitLabel(positive);
        Instruction2("CMPL", cnt, Literal(64)); Instruction1("BLEQU", LabelRef(done));
        Instruction1("BRB", LabelRef(big))
      ELSE
        MoveInto(n, count);
        Instruction2("CMPL", cnt, Literal(64)); Instruction1("BGTR", LabelRef(big));
        Instruction2("CMPL", cnt, Literal(-64)); Instruction1("BGEQ", LabelRef(done))
      END;
      EmitLabel(small);
      Instruction2("MOVL", Literal(-64), cnt); Instruction1("BRB", LabelRef(done));
      EmitLabel(big);
      Instruction2("MOVL", Literal(64), cnt);
      EmitLabel(done);
      Release(n)
    END;
    RETURN count
  END ShiftCount;

  (* ASH(x, n): x shifted left n bits, or right (sign-filling) for a
     negative n, in the wider of LONGINT and x's type (ASHL, or ASHQ for a
     HUGEINT), as PredeclaredProcedures.CheckAsh types it. A shift of the
     type's width or more leaves 0, or the sign for a right one
     (language-extensions.md, "Procedure values, ASH, MAX and MIN"), as ASHL
     and ASHQ do for any count of -128..127; but their count is a byte, so
     an n wider than a SHORTINT is first limited to -64..64 (ShiftCount).
     ASH of a CARD is SYSTEM.LSH of it, of its own type, filling with
     zeros (section 20, proposal 5) *)
  PROCEDURE ^ LogicalShift(x, n: Operand; line, column: INTEGER): Operand;

  PROCEDURE Ash(args: SyntaxTree.ExprNode; dest: Operand; line, column: INTEGER): Operand;
    VAR t: Types.Type; x, n, count, result: Operand; op: ARRAY 8 OF CHAR;
  BEGIN
    x := Expression(args, NIL);
    n := Expression(args.next, NIL);
    IF ~Types.IsInteger(x.type) OR ~Types.IsInteger(n.type) THEN RETURN Dummy() END;
    IF IsCardinal(x.type) THEN RETURN LogicalShift(x, n, line, column) END;
    t := Types.WiderOf(Types.LongInt, x.type);
    x := Widen(x, t, line, column);
    count := ShiftCount(n, x, line, column);
    IF count # n THEN n := NIL END;
    IF (dest # NIL) & (Suffix(dest.type) = Suffix(t)) THEN result := dest
    ELSIF x.kind = register THEN result := x
    ELSIF (count.kind = register) & (count # n) & ~IsQuad(x) THEN result := count (* read before written *)
    ELSE result := NewRegisterBeside(t, x, count, line, column)
    END;
    IF IsQuad(x) THEN COPY("ASHQ", op) ELSE COPY("ASHL", op) END;
    Emit3(op, count, x, result);
    IF (count # n) & (count # result) THEN Release(count) END;
    Done(n, result); Done(x, result);
    result.type := t;
    RETURN result
  END Ash;

  (* x, an integer, CHAR or SYSTEM.BYTE, zero-extended into a register of
     its own: a longword, or a pair for a quadword *)
  PROCEDURE ZeroExtended(x: Operand; line, column: INTEGER): Operand;
    VAR r: Operand;
  BEGIN
    IF IsQuad(x) THEN
      r := NewRegisterBeside(x.type, x, NIL, line, column);
      MoveInto(x, r)
    ELSE
      r := NewRegisterBeside(longword, x, NIL, line, column);
      IF Suffix(x.type) = "B" THEN Emit2("MOVZBL", x, r)
      ELSIF Suffix(x.type) = "W" THEN Emit2("MOVZWL", x, r)
      ELSE Emit2("MOVL", x, r)
      END
    END;
    Release(x);
    RETURN r
  END ZeroExtended;

  (* SYSTEM.LSH(x, n) (Lsh), and ASH of a CARD: x shifted left n bits, or right for a negative n,
     filling with zeros, at x's own width and of its type
     (language-extensions.md, "SYSTEM subset"); a count of the width or
     more leaves 0. x is zero-extended into a register, a longword (so
     that bits shifted past a byte's or a word's width are not part of the
     result) or a pair, and shifted by ASHL or ASHQ, whose count is a
     byte (ShiftCount). The VAX has no logical right shift: one of k bits
     is an arithmetic one of 1 bit, the sign bit cleared, then one of
     k - 1 bits more *)
  PROCEDURE LogicalShift(x, n: Operand; line, column: INTEGER): Operand;
    VAR t: Types.Type; count, r: Operand; op: ARRAY 8 OF CHAR; signBit: OperandSpecifier;
        right, done: ARRAY 16 OF CHAR;
  BEGIN
    t := x.type;
    r := ZeroExtended(x, line, column);
    count := ShiftCount(n, r, line, column);
    IF IsQuad(r) THEN COPY("ASHQ", op); signBit := HalfSpecifier(r, 1) ELSE COPY("ASHL", op); signBit := Specifier(r) END;
    IF count.kind = immediate THEN
      IF count.value >= 0 THEN
        IF count.value # 0 THEN Emit3(op, count, r, r) END
      ELSE
        Emit3(op, Immediate(Types.ShortInt, -1), r, r);
        Instruction2("BICL2", VaxInstructions.Hexadecimal({31}), signBit);
        IF count.value # -1 THEN Emit3(op, Immediate(Types.ShortInt, count.value + 1), r, r) END
      END
    ELSE
      IF count.kind # register THEN
        x := count;
        count := NewRegisterBeside(longword, x, r, line, column);
        Emit2("CVTBL", x, count); Release(x)
      ELSIF Suffix(count.type) = "B" THEN
        Emit2("CVTBL", count, count)
      END;
      count.type := longword;
      NewLabel(right); NewLabel(done);
      Emit1("TSTL", count); Instruction1("BLSS", LabelRef(right));
      Emit3(op, count, r, r); Instruction1("BRB", LabelRef(done));
      EmitLabel(right);
      Emit3(op, Immediate(Types.ShortInt, -1), r, r);
      Instruction2("BICL2", VaxInstructions.Hexadecimal({31}), signBit);
      Emit1("INCL", count);
      Emit3(op, count, r, r);
      EmitLabel(done);
      Release(count)
    END;
    r.type := t;
    RETURN r
  END LogicalShift;

  PROCEDURE Lsh(args: SyntaxTree.ExprNode; dest: Operand; line, column: INTEGER): Operand;
    VAR x, n: Operand;
  BEGIN
    x := Expression(args, NIL);
    n := Expression(args.next, NIL);
    IF ~Types.IsInteger(n.type) THEN RETURN Dummy() END;
    RETURN LogicalShift(x, n, line, column)
  END Lsh;

  (* SYSTEM.ROT(x, n): x rotated left n bits, or right for a negative n,
     within x's own width, n taken modulo the width, so its low bits,
     AND (width - 1), which is the floored modulo of any two's complement
     n. A longword by ROTL; a byte or a word w bits wide is zero-extended
     into a longword, multiplied by 2^w + 1 to hold it twice, side by
     side, shifted left by n MOD w, and right by w, where its low w bits
     are the rotated value; a quadword by poc's runtime, POC_ROTQ *)
  PROCEDURE Rot(args: SyntaxTree.ExprNode; dest: Operand; line, column: INTEGER): Operand;
    VAR t: Types.Type; x, n, k, r: Operand; w: LONGINT;
  BEGIN
    x := Expression(args, NIL);
    n := Expression(args.next, NIL);
    IF ~Types.IsInteger(n.type) THEN RETURN Dummy() END;
    t := x.type;
    IF IsQuad(x) THEN
      x := InRegister(x, line, column);
      n := Widen(n, Types.HugeInt, line, column);
      RETURN QuadRuntime("POC_ROTQ", t, x, n, line, column)
    END;
    w := 8 * VaxTypes.Size(t);
    IF n.kind = immediate THEN
      k := Immediate(Types.ShortInt, n.value MOD w)
    ELSE
      k := NewRegisterBeside(longword, n, x, line, column);
      IF IsQuad(n) THEN Emit3("BICL3", Immediate(longword, -w), LowHalf(n), k)
      ELSE MoveInto(n, k); Emit2("BICL2", Immediate(longword, -w), k)
      END;
      Release(n)
    END;
    IF (k.kind = immediate) & (k.value = 0) THEN
      r := ZeroExtended(x, line, column)
    ELSIF w = 32 THEN
      r := NewRegisterBeside(longword, x, k, line, column);
      Emit3("ROTL", k, x, r);
      Release(x)
    ELSE
      r := ZeroExtended(x, line, column);
      Emit2("MULL2", Immediate(longword, ASH(1, w) + 1), r);
      Emit3("ASHL", k, r, r);
      Emit3("ASHL", Immediate(Types.ShortInt, -w), r, r)
    END;
    IF k.kind = register THEN Release(k) END;
    r.type := t;
    RETURN r
  END Rot;

  (* SYSTEM.BIT(a, n): bit n MOD 8 of the byte at a + n DIV 8 (floored),
     for any n (language-extensions.md, "SYSTEM subset"), which is BBC's
     own bit field: a position, any signed longword, from a base address.
     A quadword n is split: the byte n DIV 8 (ASHQ) added to the base, and
     n MOD 8 its position *)
  PROCEDURE Bit(args: SyntaxTree.ExprNode; dest: Operand; line, column: INTEGER): Operand;
    VAR a, n, base, pos, q, r: Operand; zero: ARRAY 16 OF CHAR;
  BEGIN
    a := Expression(args, NIL);
    n := Expression(args.next, NIL);
    base := NewRegisterBeside(longword, a, n, line, column);
    Emit2("MOVL", a, base); Release(a);
    IF IsQuad(n) THEN
      q := NewRegisterBeside(n.type, n, base, line, column);
      Emit3("ASHQ", Immediate(Types.ShortInt, -3), n, q);
      Emit2("ADDL2", LowHalf(q), base); Release(q);
      pos := NewRegisterBeside(longword, n, base, line, column);
      Emit3("BICL3", Immediate(longword, -8), LowHalf(n), pos);
      Release(n)
    ELSIF n.kind = immediate THEN
      pos := n
    ELSE
      pos := Widen(n, longword, line, column)
    END;
    r := NewRegisterBeside(Types.Boolean, base, pos, line, column);
    NewLabel(zero);
    Emit1("CLRB", r);
    Instruction3("BBC", Specifier(pos), DeferredThrough(base), LabelRef(zero));
    Emit1("INCB", r);
    EmitLabel(zero);
    Release(base); IF pos.kind # immediate THEN Release(pos) END;
    RETURN r
  END Bit;

  (* A call of the predeclared procedure name; a function's value, or NIL *)
  (* LEN(a) or LEN(a, n), not constant, so of an open dimension of a, an
     open array (a fixed one's is folded): its length, a LONGINT - under
     -OC a quadword, its high longword zero (section 14) *)
  PROCEDURE Len(args: SyntaxTree.ExprNode; line, column: INTEGER): Operand;
    VAR x, r: Operand; v: Types.Value; dim: INTEGER;
  BEGIN
    x := Expression(args, NIL);
    IF x.standIn THEN RETURN x END;
    dim := 0;
    IF args.next # NIL THEN v := ConstantEvaluator.Evaluate(args.next, scope); dim := SHORT(v.intVal) END;
    IF (x.lens = NIL) OR (dim >= OpenDims(x.type)) THEN
      Unsupported(line, column, "LEN of this array"); Release(x); RETURN Dummy()
    END;
    r := NewRegister(Types.LongInt, line, column);
    IF IsQuad(r) THEN
      Emit2("MOVL", LengthOf(x, dim), LowHalf(r));
      Instruction1("CLRL", HalfSpecifier(r, 1))
    ELSE
      Emit2("MOVL", LengthOf(x, dim), r)
    END;
    Release(x);
    RETURN r
  END Len;

  (* An inline check that fails with code: branch, the branch for its
     holding, over the trap *)
  PROCEDURE TrapUnless(branch: ARRAY OF CHAR; code, line, column: INTEGER);
    VAR ok: ARRAY 16 OF CHAR;
  BEGIN
    NewLabel(ok); Instruction1(branch, LabelRef(ok)); Trap(code, line, column); EmitLabel(ok)
  END TrapUnless;

  (* ENTIER(x), x a real: the largest LONGINT not greater than x (section
     14, item 9), as on LLVM (GenerateEntier). An x whose floor does not
     fit is a trap (code 8, at ENTIER's position), tested first against
     -2^(w-1) and 2^(w-1) for a LONGINT of w bits, both exact in either
     format. Under -O2, a longword: CVTxL truncates toward zero, then, when
     converting that back gives more than x, 1 less; the round trip is
     exact wherever it matters, as LLVM's is. Under -OC, a quadword, which
     no VAX instruction converts to: POC_ENTIERQ, with x by reference as a
     G_floating (a REAL widened first, exactly), its result in R0 and R1 *)
  PROCEDURE Entier(v: Operand; line, column: INTEGER): Operand;
    VAR s: CHAR; n, back, g: Operand; op: ARRAY 8 OF CHAR; low, high: OperandSpecifier;
        bad, done: ARRAY 16 OF CHAR;
  BEGIN
    IF ~IsReal(v.type) THEN RETURN Dummy() END;
    s := Suffix(v.type);
    IF Suffix(Types.LongInt) = "L" THEN
      low := VaxInstructions.Real("-2147483648.0", s); high := VaxInstructions.Real("2147483648.0", s)
    ELSE
      low := VaxInstructions.Real("-9223372036854775808.0", s); high := VaxInstructions.Real("9223372036854775808.0", s)
    END;
    NewLabel(bad); NewLabel(done);
    Op("CMP", s, "", op);
    Instruction2(op, Specifier(v), low); Instruction1("BLSS", LabelRef(bad));
    Instruction2(op, Specifier(v), high); Instruction1("BLSS", LabelRef(done));
    EmitLabel(bad); Trap(8, line, column); EmitLabel(done);
    IF Suffix(Types.LongInt) = "L" THEN
      n := NewRegisterBeside(Types.LongInt, v, NIL, line, column);
      COPY("CVT", op); AppendChar(op, s); AppendChar(op, "L"); Emit2(op, v, n);
      back := NewRegisterBeside(v.type, v, n, line, column);
      COPY("CVTL", op); AppendChar(op, s); Emit2(op, n, back);
      NewLabel(done);
      Op("CMP", s, "", op); Emit2(op, back, v); Instruction1("BLEQ", LabelRef(done));
      Emit1("DECL", n);
      EmitLabel(done);
      Release(back); Release(v);
      RETURN n
    END;
    IF s = "F" THEN
      g := NewRegisterBeside(Types.LongReal, v, NIL, line, column);
      Emit2("CVTFG", v, g); Release(v); v := g
    END;
    RETURN RuntimeOf("POC_ENTIERQ", v, Types.LongInt, line, column)
  END Entier;

  (* NEW(p), and NEW(p, n0, ..., nk-1) for a pointer to an open array
     (section 14, item 3): rtl/vax's GarbageCollectedHeap.Allocate(size,
     tag) by CALLG (section 15, proposal 9), whose result in R0, the
     block's address past its tag, is stored in p. (When there is no
     memory, Allocate traps 11 itself, PLAN.md "Ongoing implementation
     enhancements" 15; the tests of R0 below are from before.) tag is the record's type descriptor
     (RecordTagRef), or for an array its element type's when that holds
     pointers, else 0 (ArrayTag). An
     open array's lengths come first, as on LLVM, each kept in the frame
     and checked to be positive, then the block's size from them, the
     product times the element's size plus DataOffset, checked to be less
     than 2^31 (code 7 for either, at NEW's position; VMS's P0 region is a
     gigabyte); the lengths are stored in the block's first longwords
     before p is. *)
  (* ---- Field initializers (Phase 11 D17) ---- *)

  (* rec's entry in the module's list of initialization procedures *)
  PROCEDURE InitRecordOf(rec: Types.RecordType): InitRecord;
    VAR e, tail: InitRecord;
  BEGIN
    e := initRecords; tail := NIL;
    WHILE (e # NIL) & (e.rec # rec) DO tail := e; e := e.next END;
    IF e = NIL THEN
      NEW(e); e.rec := rec; e.wanted := FALSE; e.emitted := FALSE; e.next := NIL;
      IF tail = NIL THEN initRecords := e ELSE tail.next := e END
    END;
    RETURN e
  END InitRecordOf;

  (* The symbol of rec's initialization procedure, "<Module>.<path>.-init"
     as on LLVM (VaxTypes.MakeSymbol): a record the front end named
     (initPath) has it defined by its own module, which may be another;
     any other is this module's, named -anon<n> here the first time it is
     needed, which asks for its procedure. Whether the symbol is another
     module's, reached by G^ *)
  PROCEDURE InitSymbol(rec: Types.RecordType; VAR symbol: VaxTypes.Symbol; line, column: INTEGER): BOOLEAN;
    VAR e: InitRecord; full: ARRAY 2 * 256 + 8 OF CHAR;
  BEGIN
    IF rec.moduleName = NIL THEN rec.moduleName := Names.Intern(module.name^) END;
    IF (rec.initPath[0] = 0X) & Names.Equals(rec.moduleName, module.name^) THEN
      INC(anonymousInits);
      COPY("-anon", rec.initPath); AppendInt(rec.initPath, anonymousInits);
      e := InitRecordOf(rec); e.wanted := TRUE
    ELSIF rec.initPath[0] = 0X THEN
      Unsupported(line, column, "a record of another module's whose field initializers cannot be reached from here")
    END;
    COPY(rec.moduleName^, full); Append(full, "."); Append(full, rec.initPath); Append(full, ".-init");
    VaxTypes.MakeSymbol(full, symbol);
    IF ~Names.Equals(rec.moduleName, module.name^) THEN AddExternal(symbol); RETURN TRUE END;
    RETURN FALSE
  END InitSymbol;

  (* rec's initialization procedure called with addr, a register holding
     the address of a record of type rec: CALLS #1, the address pushed *)
  PROCEDURE InitRecordAt(addr: Operand; rec: Types.RecordType; line, column: INTEGER);
    VAR symbol: VaxTypes.Symbol; called: OperandSpecifier;
  BEGIN
    IF InitSymbol(rec, symbol, line, column) THEN called := ExternalRef(symbol) ELSE called := LabelRef(symbol) END;
    Emit1("PUSHL", addr);
    FreeR0R1(line, column);
    Instruction2("CALLS", Literal(1), called)
  END InitRecordAt;

  (* count records of the type element's innermost element type (a fixed
     array of them multiplying count), one after another from addr,
     initialized: a loop over them, its registers from R2, which a call
     keeps, pinned. count an operand of a longword, at least 1 *)
  PROCEDURE InitElements(addr: Operand; element: Types.Type; count: Operand; line, column: INTEGER);
    VAR p, c: Operand; size, n: LONGINT; loop, done: ARRAY 16 OF CHAR;
  BEGIN
    p := NewRegisterFrom(longword, 2, line, column); Emit2("MOVL", addr, p); p.pinned := TRUE;
    c := NewRegisterFrom(longword, 2, line, column); c.pinned := TRUE;
    IF count.kind = immediate THEN
      n := count.value;
      WHILE element IS Types.ArrayType DO
        n := n * element(Types.ArrayType).length; element := element(Types.ArrayType).elementType
      END;
      Emit2("MOVL", Immediate(longword, n), c)
    ELSE
      Emit2("MOVL", count, c);
      WHILE element IS Types.ArrayType DO
        Emit2("MULL2", Immediate(longword, element(Types.ArrayType).length), c);
        element := element(Types.ArrayType).elementType
      END
    END;
    size := VaxTypes.Size(element);
    NewLabel(loop); NewLabel(done);
    EmitLabel(loop);
    InitRecordAt(p, element(Types.RecordType), line, column);
    Emit2("ADDL2", Immediate(longword, size), p);
    Emit1("DECL", c);
    Instruction1("BLEQ", LabelRef(done));
    Instruction1("JMP", LongRef(loop));
    EmitLabel(done);
    Release(p); Release(c)
  END InitElements;

  (* The variable of type t at the address in addr, a register, already
     zero, given its fields' defaults if Types.NeedsInit(t): a record by
     its initialization procedure, a fixed array element by element *)
  PROCEDURE InitializeAt(addr: Operand; t: Types.Type; line, column: INTEGER);
  BEGIN
    IF ~Types.NeedsInit(t) THEN RETURN END;
    IF t IS Types.RecordType THEN InitRecordAt(addr, t(Types.RecordType), line, column)
    ELSE InitElements(addr, t, Immediate(longword, 1), line, column)
    END
  END InitializeAt;

  PROCEDURE New(args: SyntaxTree.ExprNode; line, column: INTEGER);
    VAR de: SyntaxTree.DesignatorExprNode; obj: SymbolTable.Object; t, base, elem: Types.Type;
        target, v, q, total: Operand; e: SyntaxTree.ExprNode; dims, j, s, list: INTEGER;
        size, offset: LONGINT; tag: OperandSpecifier; text: ARRAY 160 OF CHAR;
        skip, over: ARRAY 16 OF CHAR; allocate: VaxTypes.Symbol;

    (* the lengths' slot j *)
    PROCEDURE Length(j: INTEGER): Operand;
      VAR x: Operand;
    BEGIN
      x := NewOperand(memory, longword); x.offset := SlotOffset(s, dims + 1) + 4 * j;
      RETURN x
    END Length;

    (* total := total * factor, a longword, checked *)
    PROCEDURE Multiply(factor: OperandSpecifier);
    BEGIN
      q := NewRegister(Types.HugeInt, line, column);
      Instruction4("EMUL", factor, Specifier(total), Literal(0), Specifier(q));
      Instruction1("TSTL", HalfSpecifier(q, 1)); TrapUnless("BEQL", 7, line, column);
      Instruction1("TSTL", HalfSpecifier(q, 0)); TrapUnless("BGEQ", 7, line, column);
      Instruction2("MOVL", HalfSpecifier(q, 0), Specifier(total));
      Release(q)
    END Multiply;

  BEGIN
    IF ~(args IS SyntaxTree.DesignatorExprNode) THEN RETURN END;
    de := args(SyntaxTree.DesignatorExprNode);
    obj := Resolve(de.designator.qualifier, de.designator.name, de.line, de.column);
    IF (obj = NIL) OR (obj.class # SymbolTable.varClass) THEN RETURN END;
    t := StaticType(de.designator, obj);
    IF ~IsSlicePointer(t) THEN
      COPY("NEW of a pointer of type ", text);
      IF t # NIL THEN Types.Describe(t, text) ELSE Append(text, "this") END;
      Append(text, " (Phase 16)");
      Unsupported(line, column, text); RETURN
    END;
    base := t(Types.PointerType).base;
    dims := OpenDims(base); s := -1; total := NIL;
    IF dims > 0 THEN
      SpillAll;
      s := AllocateSlots(dims + 1);
      IF s < 0 THEN Unsupported(line, column, "NEW when the frame is full"); RETURN END;
      total := Length(dims);
      e := args.next;
      FOR j := 0 TO dims - 1 DO
        v := Expression(e, NIL);
        IF IsQuad(v) THEN
          Instruction1("TSTL", HalfSpecifier(v, 1)); TrapUnless("BEQL", 7, line, column);
          Instruction2("MOVL", HalfSpecifier(v, 0), Specifier(Length(j)))
        ELSE
          MoveInto(v, Length(j))
        END;
        Release(v);
        Emit1("TSTL", Length(j)); TrapUnless("BGTR", 7, line, column);
        e := e.next
      END;
      Emit2("MOVL", Length(0), total);
      FOR j := 1 TO dims - 1 DO Multiply(Specifier(Length(j))) END;
      elem := OpenBase(base);
      size := VaxTypes.Size(elem);
      IF size # 1 THEN Multiply(Literal(size)) END;
      offset := DataOffset(base);
      IF offset # 0 THEN
        Instruction2("ADDL2", Literal(offset), Specifier(total));
        TrapUnless("BVC", 7, line, column)
      END;
      tag := ArrayTagRef(elem)
    ELSIF base IS Types.RecordType THEN
      tag := RecordTagRef(base(Types.RecordType))
    ELSE
      tag := ArrayTagRef(base(Types.ArrayType).elementType)
    END;
    target := Locate(de.designator, obj, de.line, de.column);
    list := AllocateSlots(3);
    IF list < 0 THEN Unsupported(line, column, "NEW when the frame is full"); RETURN END;
    Instruction2("MOVL", Literal(2), Specifier(ListEntry(list, 2, 0)));
    IF total # NIL THEN Emit2("MOVL", total, ListEntry(list, 2, 1))
    ELSE Instruction2("MOVL", Literal(VaxTypes.Size(base)), Specifier(ListEntry(list, 2, 1)))
    END;
    IF tag = NIL THEN Emit1("CLRL", ListEntry(list, 2, 2))
    ELSE Instruction2("MOVAB", tag, Specifier(ListEntry(list, 2, 2)))
    END;
    FreeR0R1(line, column);
    VaxTypes.MakeSymbol("GarbageCollectedHeap.Allocate", allocate); allocates := TRUE;
    AddExternal(allocate);
    Instruction2("CALLG", Specifier(ListEntry(list, 2, 0)), ExternalRef(allocate));
    ReleaseSlots(list, 3);
    IF dims > 0 THEN
      (* the lengths, in a block there is. Each store is at most 11 bytes
         (MOVL and two operands of a longword displacement each), so a
         byte branch, which reaches 127, skips 11; past that a byte branch
         goes over a JMP L^ that does *)
      NewLabel(skip);
      Instruction1("TSTL", Reg(0));
      IF dims <= 11 THEN Instruction1("BEQL", LabelRef(skip))
      ELSE
        NewLabel(over); Instruction1("BNEQ", LabelRef(over));
        Instruction1("JMP", LongRef(skip));
        EmitLabel(over)
      END;
      FOR j := 0 TO dims - 1 DO
        IF j > 0 THEN Instruction2("MOVL", Specifier(Length(j)), Displaced(4 * j, 0))
        ELSE Instruction2("MOVL", Specifier(Length(j)), DeferredReg(0))
        END
      END;
      EmitLabel(skip)
    END;
    Instruction2("MOVL", Reg(0), Specifier(target));
    Release(target);
    IF Types.NeedsInit(base) THEN
      (* the defaults, once p holds the block, and not if there is none *)
      v := NewRegisterFrom(longword, 2, line, column); v.pinned := TRUE;
      Instruction2("MOVL", Reg(0), Specifier(v));
      NewLabel(skip); NewLabel(over);
      Instruction1("BNEQ", LabelRef(over)); Instruction1("JMP", LongRef(skip)); EmitLabel(over);
      IF dims > 0 THEN
        Instruction2("ADDL2", Literal(DataOffset(base)), Specifier(v));
        total := NewRegisterFrom(longword, 2, line, column); Emit2("MOVL", Length(0), total);
        FOR j := 1 TO dims - 1 DO Emit2("MULL2", Length(j), total) END;
        InitElements(v, OpenBase(base), total, line, column); Release(total)
      ELSIF base IS Types.ArrayType THEN (* a fixed array's elements start the block *)
        InitializeAt(v, base, line, column)
      ELSE
        InitializeAt(v, base, line, column)
      END;
      EmitLabel(skip);
      Release(v)
    END;
    IF dims > 0 THEN ReleaseSlots(s, dims + 1) END
  END New;

  (* SYSTEM.NEW(p, n): a raw block of n bytes, zeroed, from the
     collector's Allocate with tag 0, so that it is kept while something
     points at it but never looked into, as on LLVM; its address, stored
     in p (Allocate traps 11 itself when there is no memory). An n that is not positive, or does not fit
     a longword, is NEW's length trap (code 7, at its position), as on
     LLVM. *)
  PROCEDURE SystemNew(args: SyntaxTree.ExprNode; line, column: INTEGER);
    VAR de: SyntaxTree.DesignatorExprNode; obj: SymbolTable.Object;
        target, v, n: Operand; list: INTEGER;
        allocate: VaxTypes.Symbol;
  BEGIN
    IF (args = NIL) OR ~(args IS SyntaxTree.DesignatorExprNode) OR (args.next = NIL) THEN RETURN END;
    de := args(SyntaxTree.DesignatorExprNode);
    obj := Resolve(de.designator.qualifier, de.designator.name, de.line, de.column);
    IF (obj = NIL) OR (obj.class # SymbolTable.varClass) THEN RETURN END;
    v := Expression(args.next, NIL);
    IF IsQuad(v) THEN
      Instruction1("TSTL", HalfSpecifier(v, 1)); TrapUnless("BEQL", 7, line, column);
      n := NewRegisterBeside(Types.Address, v, NIL, line, column);
      Instruction2("MOVL", HalfSpecifier(v, 0), Specifier(n));
      Release(v)
    ELSE
      n := Widen(InRegister(v, line, column), Types.Address, line, column)
    END;
    Emit1("TSTL", n); TrapUnless("BGTR", 7, line, column);
    list := AllocateSlots(3);
    IF list < 0 THEN Unsupported(line, column, "SYSTEM.NEW when the frame is full"); RETURN END;
    Instruction2("MOVL", Literal(2), Specifier(ListEntry(list, 2, 0)));
    Emit2("MOVL", n, ListEntry(list, 2, 1));
    Release(n);
    Emit1("CLRL", ListEntry(list, 2, 2));
    FreeR0R1(line, column);
    VaxTypes.MakeSymbol("GarbageCollectedHeap.Allocate", allocate); allocates := TRUE;
    AddExternal(allocate);
    Instruction2("CALLG", Specifier(ListEntry(list, 2, 0)), ExternalRef(allocate));
    ReleaseSlots(list, 3);
    target := Locate(de.designator, obj, de.line, de.column);
    Instruction2("MOVL", Reg(0), Specifier(target));
    Release(target)
  END SystemNew;

  (* ---- SYSTEM (Appendix C), for rtl/vax's collector (section 15) ---- *)

  (* a, an address of any integer type, as a longword in a register of
     its own, pinned: a quadword's low longword, a narrower one
     sign-extended *)
  PROCEDURE AddressRegister(a: Operand; line, column: INTEGER): Operand;
    VAR r: Operand;
  BEGIN
    IF IsQuad(a) THEN
      r := NewRegisterBeside(longword, a, NIL, line, column);
      Emit2("MOVL", LowHalf(a), r);
      Release(a)
    ELSIF a.kind = immediate THEN
      r := NewRegister(longword, line, column);
      a.type := longword; MoveInto(a, r)
    ELSE
      r := InRegister(Widen(a, longword, line, column), line, column)
    END;
    r.type := longword; r.pinned := TRUE;
    RETURN r
  END AddressRegister;

  (* SYSTEM.ADR(v): v's address, a longword, by MOVAx (AddressInto), into
     dest when that is a longword *)
  PROCEDURE Adr(args: SyntaxTree.ExprNode; dest: Operand; line, column: INTEGER): Operand;
    VAR r: Operand;
  BEGIN
    IF (dest # NIL) & (Suffix(dest.type) = "L") THEN r := dest
    ELSE r := NewRegister(Types.Address, line, column)
    END;
    IF ~AddressInto(args, r) THEN
      Unsupported(line, column, "SYSTEM.ADR of this"); Release(r); RETURN Dummy()
    END;
    RETURN r
  END Adr;

  (* SYSTEM.GET(a, v): v := the value of v's type at address a, a's
     register the base of the source *)
  PROCEDURE Get(args: SyntaxTree.ExprNode; line, column: INTEGER);
    VAR de: SyntaxTree.DesignatorExprNode; obj: SymbolTable.Object; r, src, target: Operand;
  BEGIN
    r := AddressRegister(Expression(args, NIL), line, column);
    IF ~(args.next IS SyntaxTree.DesignatorExprNode) THEN Release(r); RETURN END;
    de := args.next(SyntaxTree.DesignatorExprNode);
    obj := Resolve(de.designator.qualifier, de.designator.name, de.line, de.column);
    IF (obj = NIL) OR (obj.class # SymbolTable.varClass) THEN Release(r); RETURN END;
    target := Locate(de.designator, obj, de.line, de.column);
    src := NewOperand(memory, target.type); src.baseOp := r; src.ownsBase := TRUE;
    MoveInto(src, target);
    Release(src); Release(target)
  END Get;

  (* SYSTEM.PUT(a, x): x's value, of x's own type, written at address a,
     a's register the base of the destination *)
  PROCEDURE Put(args: SyntaxTree.ExprNode; line, column: INTEGER);
    VAR r, v, dst: Operand;
  BEGIN
    r := AddressRegister(Expression(args, NIL), line, column);
    v := Expression(args.next, NIL);
    IF v.standIn THEN Release(r); RETURN END;
    dst := NewOperand(memory, v.type); dst.baseOp := r; dst.ownsBase := TRUE;
    MoveInto(v, dst);
    Release(v); Release(dst)
  END Put;

  (* SYSTEM.MOVE(a0, a1, n): POC_MOVE(a0, a1, n), poc's runtime, each a
     longword by value, written straight into the argument list (a
     narrower one sign-extended, a quadword n's low longword, as LLVM's on
     a 32-bit target), which moves as LLVM's memmove: blocks that overlap
     as through a copy, nothing when n <= 0 *)
  PROCEDURE Move(args: SyntaxTree.ExprNode; line, column: INTEGER);
    VAR list, i: INTEGER; e: SyntaxTree.ExprNode; x, entry: Operand;
  BEGIN
    list := AllocateSlots(4);
    IF list < 0 THEN Unsupported(line, column, "a call when the frame is full"); RETURN END;
    Instruction2("MOVL", Literal(3), Specifier(ListEntry(list, 3, 0)));
    e := args;
    FOR i := 1 TO 3 DO
      x := Expression(e, NIL); entry := ListEntry(list, 3, i);
      IF IsQuad(x) THEN Emit2("MOVL", LowHalf(x), entry) ELSE MoveInto(x, entry) END;
      Release(x); e := e.next
    END;
    FreeR0R1(line, column);
    Instruction2("CALLG", Specifier(ListEntry(list, 3, 0)), ExternalRef("POC_MOVE"));
    AddExternal("POC_MOVE");
    ReleaseSlots(list, 4)
  END Move;

  (* The predeclared VAL(target, x) under -range-checks: code 14 with VAL's
     message, at VAL's own position, when x's value is not one of target's,
     as LLVM's EmitValRangeCheck. Nothing when every value of x fits. Between
     signed types CVT sets V when the value does not fit (MACRO 9-16), and
     a quadword must first have as its high longword its low one's sign.
     Otherwise x, read unsigned, must be at most the largest value both
     types have, 2^limitBits - 1, so a negative x fails too: a quadword's
     high longword is 0, or positive when limitBits is 63, and its low one
     is compared when limitBits is below 32. *)
  PROCEDURE ValRangeCheck(x: Operand; target: Types.Type; line, column: INTEGER);
    VAR xSigned, targetSigned: BOOLEAN; xBits, targetBits, limitBits, limit: LONGINT;
        s: CHAR; scratch: Operand; op: ARRAY 8 OF CHAR; ok, trap: ARRAY 16 OF CHAR;
  BEGIN
    xSigned := ~IsCardinal(x.type); targetSigned := ~IsCardinal(target);
    xBits := 8 * VaxTypes.Size(x.type); targetBits := 8 * VaxTypes.Size(target);
    IF (xSigned = targetSigned) & (xBits <= targetBits) OR ~xSigned & targetSigned & (xBits < targetBits) THEN
      RETURN
    END;
    s := Suffix(x.type);
    NewLabel(ok); trap[0] := 0X;
    COPY("CVT", op); AppendChar(op, s); AppendChar(op, Suffix(target));
    IF xSigned & targetSigned & (s = "Q") THEN
      scratch := NewRegisterBeside(longword, x, NIL, line, column);
      Instruction3("ASHL", Literal(-31), Specifier(LowHalf(x)), Specifier(scratch));
      Instruction2("CMPL", Specifier(scratch), HalfSpecifier(x, 1));
      IF targetBits = 32 THEN Instruction1("BEQL", LabelRef(ok))
      ELSE
        NewLabel(trap); Instruction1("BNEQ", LabelRef(trap));
        COPY("CVTL", op); AppendChar(op, Suffix(target));
        Emit2(op, LowHalf(x), scratch); Instruction1("BVC", LabelRef(ok))
      END;
      Release(scratch)
    ELSIF xSigned & targetSigned THEN
      scratch := NewRegisterBeside(target, x, NIL, line, column);
      Emit2(op, x, scratch); Instruction1("BVC", LabelRef(ok));
      Release(scratch)
    ELSE
      IF targetSigned THEN limitBits := targetBits - 1
      ELSIF xBits <= targetBits THEN limitBits := xBits - 1
      ELSE limitBits := targetBits
      END;
      limit := 1; limit := ASH(limit, limitBits) - 1;
      IF s # "Q" THEN
        Op("CMP", s, "", op); Emit2(op, x, Immediate(x.type, limit)); Instruction1("BLEQU", LabelRef(ok))
      ELSIF limitBits = 63 THEN
        Instruction1("TSTL", HalfSpecifier(x, 1)); Instruction1("BGEQ", LabelRef(ok))
      ELSIF limitBits = 32 THEN
        Instruction1("TSTL", HalfSpecifier(x, 1)); Instruction1("BEQL", LabelRef(ok))
      ELSE
        NewLabel(trap);
        Instruction1("TSTL", HalfSpecifier(x, 1)); Instruction1("BNEQ", LabelRef(trap));
        Emit2("CMPL", LowHalf(x), Immediate(longword, limit)); Instruction1("BLEQU", LabelRef(ok))
      END
    END;
    IF trap[0] # 0X THEN EmitLabel(trap) END;
    Trap(14 + 2 * messageWord, line, column);
    EmitLabel(ok)
  END ValRangeCheck;

  (* SYSTEM.VAL(T, x): x's bytes read as a T, as on LLVM. x of T's size,
     or wider and neither a real, is x itself retyped (a quadword's low
     longword: the VAX is little-endian); x narrower is sign-extended if
     it is an integer, else zero-extended, to a T of at most a longword.
     A real is converted to nothing, only retyped. checked is the
     predeclared VAL(T, x), the same bits, and with -range-checks an x
     that does not fit traps first (ValRangeCheck). *)
  PROCEDURE Val(args: SyntaxTree.ExprNode; checked: BOOLEAN; dest: Operand; line, column: INTEGER): Operand;
    VAR target: Types.Type; x, r: Operand; ts, xs: LONGINT; op: ARRAY 8 OF CHAR; text: ARRAY 160 OF CHAR;
  BEGIN
    target := NIL;
    IF args IS SyntaxTree.DesignatorExprNode THEN
      target := NamedType(args(SyntaxTree.DesignatorExprNode).designator.qualifier,
        args(SyntaxTree.DesignatorExprNode).designator.name)
    END;
    IF target = NIL THEN Unsupported(line, column, "SYSTEM.VAL to this type"); RETURN Dummy() END;
    x := Expression(args.next, NIL);
    IF x.standIn THEN RETURN x END;
    ts := VaxTypes.Size(target); xs := VaxTypes.Size(x.type);
    IF x.type = Types.NilType THEN xs := 4 END;
    IF (x.kind = immediate) & (IsReal(target) # IsReal(x.type)) THEN
      (* an immediate is converted by MACRO, not reinterpreted *)
      x := InRegister(x, line, column)
    ELSIF (x.kind = memory) & (x.index # NIL) & (ts # xs) THEN
      (* index mode scales by the operand's size (Fit) *)
      x := InRegister(x, line, column)
    END;
    IF checked & rangeChecks THEN ValRangeCheck(x, target, line, column) END;
    IF (ts = xs) OR (ts < xs) & ~IsReal(target) & ~IsReal(x.type) & (x.kind # register) THEN
      x.type := target; RETURN x
    ELSIF (ts < xs) & ~IsReal(target) & ~IsReal(x.type) THEN
      (* a register, or a pair: the low longword, then narrower *)
      r := NewRegisterBeside(longword, x, NIL, line, column);
      IF IsQuad(x) THEN Emit2("MOVL", LowHalf(x), r) ELSE Emit2("MOVL", x, r) END;
      Release(x); r.type := target;
      RETURN r
    ELSIF (ts <= 4) & ~IsReal(target) & ~IsReal(x.type) THEN
      r := Target(target, x, NIL, dest, line, column);
      IF Types.IsInteger(x.type) & ~IsCardinal(x.type) THEN COPY("CVT", op) ELSE COPY("MOVZ", op) END;
      AppendChar(op, Suffix(x.type)); AppendChar(op, Suffix(target));
      Emit2(op, x, r);
      Done(x, r); r.type := target;
      RETURN r
    ELSIF (ts = 8) & ~IsReal(target) & ~IsReal(x.type) THEN
      (* into a quadword: the low longword as above, the high one its
         sign (ASHL #-31) for a signed integer, else 0 (a CARD, CHAR or
         BYTE), as LLVM's sext and zext *)
      r := NewRegisterBeside(target, x, NIL, line, column);
      IF xs = 4 THEN COPY("MOVL", op)
      ELSIF Types.IsInteger(x.type) & ~IsCardinal(x.type) THEN
        COPY("CVT", op); AppendChar(op, Suffix(x.type)); AppendChar(op, "L")
      ELSE COPY("MOVZ", op); AppendChar(op, Suffix(x.type)); AppendChar(op, "L")
      END;
      Instruction2(op, Specifier(x), HalfSpecifier(r, 0));
      Release(x);
      IF Types.IsInteger(x.type) & ~IsCardinal(x.type) THEN
        Instruction3("ASHL", Literal(-31), HalfSpecifier(r, 0), HalfSpecifier(r, 1))
      ELSE Instruction1("CLRL", HalfSpecifier(r, 1))
      END;
      RETURN r
    END;
    COPY("SYSTEM.VAL from ", text); Types.Describe(x.type, text); Append(text, " to ");
    Types.Describe(target, text);
    Unsupported(line, column, text); Release(x);
    RETURN Dummy()
  END Val;

  PROCEDURE Predeclared(name: ARRAY OF CHAR; qualified: BOOLEAN; args: SyntaxTree.ExprNode; dest: Operand;
                        line, column: INTEGER): Operand;
    VAR v: Operand; text: ARRAY 96 OF CHAR;
  BEGIN
    IF name = "ADR" THEN RETURN Adr(args, dest, line, column)
    ELSIF name = "GET" THEN Get(args, line, column); RETURN NIL
    ELSIF name = "PUT" THEN Put(args, line, column); RETURN NIL
    ELSIF name = "MOVE" THEN Move(args, line, column); RETURN NIL
    ELSIF name = "VAL" THEN RETURN Val(args, ~qualified, dest, line, column)
    END;
    IF name = "INC" THEN IncDec(TRUE, args, line, column); RETURN NIL
    ELSIF name = "DEC" THEN IncDec(FALSE, args, line, column); RETURN NIL
    ELSIF name = "INCL" THEN InclExcl(TRUE, args, line, column); RETURN NIL
    ELSIF name = "EXCL" THEN InclExcl(FALSE, args, line, column); RETURN NIL
    ELSIF name = "ASH" THEN RETURN Ash(args, dest, line, column)
    ELSIF name = "LSH" THEN RETURN Lsh(args, dest, line, column)
    ELSIF name = "ROT" THEN RETURN Rot(args, dest, line, column)
    ELSIF name = "BIT" THEN RETURN Bit(args, dest, line, column)
    ELSIF name = "COPY" THEN Copy(args, line, column); RETURN NIL
    ELSIF name = "HALT" THEN Halt(args); RETURN NIL
    ELSIF name = "ASSERT" THEN Assert(args, line, column); RETURN NIL
    ELSIF name = "NEW" THEN New(args, line, column); RETURN NIL
    ELSIF name = "LEN" THEN RETURN Len(args, line, column)
    ELSIF (name = "ABS") OR (name = "ODD") OR (name = "CHR") OR (name = "ORD") OR (name = "CAP")
          OR (name = "LONG") OR (name = "SHORT") OR (name = "ENTIER") THEN
      v := Expression(args, NIL);
      IF name = "ABS" THEN RETURN Abs(v, dest, line, column)
      ELSIF name = "ENTIER" THEN RETURN Entier(v, line, column)
      ELSIF name = "LONG" THEN RETURN Long(v, dest, line, column)
      ELSIF name = "SHORT" THEN RETURN Short(v, dest, line, column)
      ELSIF name = "ODD" THEN RETURN Odd(v, dest, line, column)
      ELSIF name = "CHR" THEN RETURN Chr(v, dest, line, column)
      ELSIF name = "ORD" THEN RETURN Ord(v, dest, line, column)
      ELSE RETURN Cap(v, dest, line, column)
      END
    END;
    COPY("the predeclared procedure ", text); Append(text, name);
    Append(text, " (outside Phase 15's slice, section 1)");
    Unsupported(line, column, text);
    RETURN Dummy()
  END Predeclared;

  (* Whether e calls a predeclared procedure *)
  PROCEDURE IsPredeclaredCall(e: SyntaxTree.DesignatorExprNode): BOOLEAN;
    VAR obj: SymbolTable.Object;
  BEGIN
    IF ~e.hasParens OR (e.designator.qualifier # NIL) THEN RETURN FALSE END;
    obj := SymbolTable.Find(scope, e.designator.name);
    RETURN (obj # NIL) & (obj.type = Types.PredeclaredProcedureType)
  END IsPredeclaredCall;

  (* e's value: an immediate, a variable, or a register (or frame slot)
     that the caller releases. dest, when not NIL, is a variable the
     result may be written to directly, if as wide. *)
  PROCEDURE Expression(e: SyntaxTree.ExprNode; dest: Operand): Operand;
  BEGIN
    IF ConstantEvaluator.IsConstantExpr(e, scope) THEN RETURN Constant(e) END;
    WITH
      e: SyntaxTree.DesignatorExprNode DO
        IF IsPredeclaredCall(e) THEN
          RETURN Predeclared(e.designator.name^, FALSE, e.args, dest, e.line, e.column)
        END;
        RETURN Designator(e, dest)
    | e: SyntaxTree.BinaryExprNode DO RETURN Binary(e, dest)
    | e: SyntaxTree.UnaryExprNode DO RETURN Unary(e, dest)
    | e: SyntaxTree.SetExprNode DO RETURN SetConstructor(e, dest)
    | e: SyntaxTree.StructuredLiteralNode DO
        Unsupported(e.line, e.column, "a record or array literal (Phase 16)"); RETURN Dummy()
    | e: SyntaxTree.NilExprNode DO RETURN Immediate(Types.NilType, 0)
    ELSE
      Unsupported(e.line, e.column, "this expression"); RETURN Dummy()
    END
  END Expression;

  (* ---- Statements ---- *)

  (* The bytes MOVC3 and MOVC5 move: a word, their length (MACRO) *)
  PROCEDURE Piece(size: LONGINT): LONGINT;
  BEGIN
    IF size > maxMove THEN RETURN maxMove END;
    RETURN size
  END Piece;

  (* MOVC3 #size, src, dst, the two addresses as operand texts, in pieces
     of at most maxMove bytes, each next one from where the last left R1
     and R3. MOVC3 overwrites R0-R5 (MACRO), so the procedure saves R2-R5
     (section 7). *)
  PROCEDURE CopyBytes(size: LONGINT; src, dst: OperandSpecifier);
    VAR n: LONGINT;
  BEGIN
    IF size <= 0 THEN RETURN END;
    n := Piece(size);
    Instruction3("MOVC3", Literal(n), src, dst);
    size := size - n;
    WHILE size > 0 DO
      n := Piece(size);
      Instruction3("MOVC3", Literal(n), DeferredReg(1), DeferredReg(3));
      size := size - n
    END;
    used := used + {2 .. 5}
  END CopyBytes;

  (* MOVC5 #length, src, #0, #size, dst: the length bytes at src, then
     zeros, size bytes in all, in pieces as CopyBytes', each next one
     zeros from where the last left R3 *)
  PROCEDURE FillBytes(length: LONGINT; src: OperandSpecifier; size: LONGINT; dst: OperandSpecifier);
    VAR n: LONGINT;
  BEGIN
    IF size <= 0 THEN RETURN END;
    n := Piece(size);
    Instruction5("MOVC5", Literal(length), src, Literal(0), Literal(n), dst);
    size := size - n;
    WHILE size > 0 DO
      n := Piece(size);
      Instruction5("MOVC5", Literal(0), DeferredReg(VaxInstructions.sp), Literal(0), Literal(n), DeferredReg(3));
      size := size - n
    END;
    used := used + {2 .. 5}
  END FillBytes;

  (* target := v, v an open array, target a fixed array of the same
     element type (voc's rule, language-extensions.md, "Array assignment";
     section 14): LEN(v) elements copied, or the trap (code 9, at
     line:column) when that is more than target's length. The bytes to move
     and both addresses are kept in slots of the frame, since MoveCounted
     overwrites R0-R5. *)
  PROCEDURE AssignOpen(v, target: Operand; line, column: INTEGER);
    VAR d: INTEGER; size: LONGINT; ok: ARRAY 16 OF CHAR; s: INTEGER; count, srcAt, dstAt: Operand;
  BEGIN
    SpillAll;
    s := AllocateSlots(3);
    count := NewOperand(memory, longword); count.offset := SlotOffset(s, 1);
    srcAt := NewOperand(memory, longword); srcAt.offset := SlotOffset(s, 2);
    dstAt := NewOperand(memory, longword); dstAt.offset := SlotOffset(s, 3);
    AddressOf(v, srcAt); AddressOf(target, dstAt);
    NewLabel(ok);
    Instruction2("CMPL", Specifier(LengthOf(v, 0)), Literal(target.type(Types.ArrayType).length));
    Instruction1("BLEQU", LabelRef(ok));
    Trap(9, line, column);
    EmitLabel(ok);
    Emit2("MOVL", LengthOf(v, 0), count);
    FOR d := 1 TO OpenDims(v.type) - 1 DO Emit2("MULL2", LengthOf(v, d), count) END;
    size := VaxTypes.Size(OpenBase(v.type));
    IF size # 1 THEN Instruction2("MULL2", Literal(size), Specifier(count)) END;
    MoveCounted(Specifier(count), Specifier(srcAt), Specifier(dstAt));
    ReleaseSlots(s, 3)
  END AssignOpen;

  (* target := value. A scalar's value is computed into the variable where
     it can be (Arithmetic's dest). An array or a record is copied by
     MOVC3, the value's size of it (voc's rule for a shorter array,
     language-extensions.md, "Array assignment"); a string constant by
     MOVC5, its characters then zeros to the array's end (decided with the
     user 2026-10-06, section 8). The target's location is found first, as
     on LLVM; a register in use besides the two operands is spilled first,
     MOVCx overwriting R0-R5. *)
  (* Before r := x for a record r whose dynamic type may differ from its
     static type - a VAR record parameter, or p^ - that they are the same,
     its tag (ParamTag, or the longword before p^; a guard after either
     leaves it so) its static type's
     descriptor, else trap 13 at the statement (Oberon2.pdf 9.1), as on
     LLVM (EmitRecordAssignmentGuard); a record of no name of its own
     cannot be extended, so it is not checked *)
  PROCEDURE RecordAssignmentCheck(s: SyntaxTree.AssignStatementNode; obj: SymbolTable.Object; target: Operand);
    VAR sel, last: SyntaxTree.Selector; tag, a: Operand; rec: Types.RecordType; ok: ARRAY 16 OF CHAR;
  BEGIN
    IF ~(target.type IS Types.RecordType) THEN RETURN END;
    rec := target.type(Types.RecordType);
    IF rec.name = NIL THEN RETURN END;
    (* the last selector but a guard, which keeps the dynamic type's
       source: d(T) := x is checked as d := x is *)
    sel := NIL; last := s.target.selectors;
    WHILE last # NIL DO
      IF ~(last IS SyntaxTree.GuardSelector) THEN sel := last END;
      last := last.next
    END;
    tag := NIL;
    IF sel = NIL THEN tag := ParamTag(obj)
    ELSIF (sel IS SyntaxTree.DereferenceSelector) & (target.kind = memory) & (target.baseOp # NIL) & (target.index = NIL) THEN
      tag := NewOperand(memory, longword); tag.baseOp := target.baseOp; tag.offset := target.offset - 4
    END;
    IF tag = NIL THEN RETURN END;
    target.pinned := TRUE;
    a := NewRegisterBeside(longword, target, NIL, s.line, s.column);
    target.pinned := FALSE;
    Instruction2("MOVAB", RecordTagRef(rec), Specifier(a));
    Emit2("CMPL", tag, a); Release(a);
    NewLabel(ok); Instruction1("BEQL", LabelRef(ok)); Trap(13, s.line, s.column); EmitLabel(ok)
  END RecordAssignmentCheck;

  PROCEDURE ^ AssignTo(target: Operand; value: SyntaxTree.ExprNode; line, column: INTEGER);

  PROCEDURE Assignment(s: SyntaxTree.AssignStatementNode);
    VAR obj: SymbolTable.Object; target: Operand; text: ARRAY 160 OF CHAR;
  BEGIN
    obj := Resolve(s.target.qualifier, s.target.name, s.target.line, s.target.column);
    IF (obj = NIL) OR (obj.class # SymbolTable.varClass) THEN RETURN END;
    IF ~IsParamType(TypeOf(obj)) THEN
      COPY("an assignment of type ", text); Types.Describe(TypeOf(obj), text); AppendWhen(TypeOf(obj), text);
      Unsupported(s.line, s.column, text); RETURN
    END;
    target := Locate(s.target, obj, s.target.line, s.target.column);
    IF ~target.standIn THEN RecordAssignmentCheck(s, obj, target) END;
    AssignTo(target, s.value, s.line, s.column)
  END Assignment;

  (* target := value, target located: a scalar computed into it where it
     can be, a string or an array or a record copied; an open array too
     long for target traps at line:column, the statement's, as the LLVM
     backend's does (until 2026-10-11 the value's) *)
  PROCEDURE AssignTo(target: Operand; value: SyntaxTree.ExprNode; line, column: INTEGER);
    VAR v: Operand;
  BEGIN
    IF target.standIn OR (target.lens # NIL) THEN (* reported, or an open array, which the checker refuses *)
      Release(target); RETURN
    ELSIF IsSliceScalar(target.type) THEN
      v := Expression(value, target);
      IF IsReal(target.type) & (IsQuad(v) OR IsCardinal(v.type)) THEN
        v := AsReal(v, target.type, value.line, value.column)
      END;
      IF Suffix(v.type) # 0X THEN MoveInto(v, target) END
    ELSIF ConstantEvaluator.IsConstantExpr(value, scope)
          & ~IsStructuredConstant(value) THEN
      (* a string; a structured constant is copied as a variable is, below *)
      v := StringArgument(value, 0);
      IF v.type IS Types.ArrayType THEN
        SpillAll;
        FillBytes(v.type(Types.ArrayType).length - 1, Specifier(v), VaxTypes.Size(target.type), Specifier(target))
      END
    ELSE
      v := Expression(value, NIL);
      IF v.lens # NIL THEN
        AssignOpen(v, target, line, column)
      ELSE
        (* a record, the target's size: one of an extension assigned to
           one of its base type gives only the base's fields; an array,
           the source's, which may be shorter (language-extensions.md,
           "Array assignment") *)
        SpillAll;
        IF target.type IS Types.RecordType THEN CopyBytes(VaxTypes.Size(target.type), Specifier(v), Specifier(target))
        ELSE CopyBytes(VaxTypes.Size(v.type), Specifier(v), Specifier(target))
        END
      END
    END;
    Release(v); Release(target)
  END AssignTo;

  (* ---- Conditions and jumps ----

     A jump to a statement's label is JMP L^<label>, which reaches
     anywhere, so no statement is too long (the design's section 3); a
     condition jumps by a byte branch over it: "Bxx L_n / JMP L^<label> /
     L_n:", Bxx the branch for not jumping. *)

  PROCEDURE Jump(label: ARRAY OF CHAR);
  BEGIN
    Instruction1("JMP", LongRef(label))
  END Jump;

  (* JMP L^label unless the branch stay is taken *)
  PROCEDURE JumpUnless(stay, label: ARRAY OF CHAR);
    VAR over: ARRAY 16 OF CHAR;
  BEGIN
    NewLabel(over); Instruction1(stay, LabelRef(over)); Jump(label); EmitLabel(over)
  END JumpUnless;

  (* To label when the BOOLEAN value v is sense, by its low bit *)
  PROCEDURE JumpOnValue(v: Operand; label: ARRAY OF CHAR; sense: BOOLEAN);
    VAR over: ARRAY 16 OF CHAR;
  BEGIN
    NewLabel(over);
    IF sense THEN EmitBranch("BLBC", v, over) ELSE EmitBranch("BLBS", v, over) END;
    Jump(label); EmitLabel(over);
    Release(v)
  END JumpOnValue;

  (* To label when a <op> b is sense; a and b released *)
  PROCEDURE JumpOnRelation(op: INTEGER; a, b: Operand; label: ARRAY OF CHAR; sense: BOOLEAN;
                           line, column: INTEGER);
    VAR stay, isFalse: ARRAY 16 OF CHAR;
  BEGIN
    IF IsStringRelation(a, b) THEN a := StringCompare(a, b, line, column); b := Immediate(longword, 0) END;
    IF ~PrepareRelation(op, a, b, line, column) THEN RETURN END;
    IF IsQuad(a) THEN
      NewLabel(stay); NewLabel(isFalse);
      IF sense THEN
        QuadBranches(op, a, b, stay, isFalse, FALSE); Jump(label)
      ELSE
        QuadBranches(op, a, b, isFalse, stay, TRUE); EmitLabel(isFalse); Jump(label)
      END;
      EmitLabel(stay)
    ELSE
      CompareOperands(a, b);
      IF sense THEN FalseBranch(op, IsUnsigned(a.type), stay)
      ELSE FalseBranch(Negated(op), IsUnsigned(a.type), stay)
      END;
      JumpUnless(stay, label);
      Release(a); Release(b)
    END
  END JumpOnRelation;

  (* To label when x IN s is sense, by its bit (InBranches, In64Branches) *)
  PROCEDURE JumpOnIn(x, s: Operand; label: ARRAY OF CHAR; sense: BOOLEAN; line, column: INTEGER);
    VAR stay, isFalse: ARRAY 16 OF CHAR; wide: BOOLEAN;
  BEGIN
    wide := s.type = Types.Set64;
    IF wide THEN PrepareIn64(x, s, line, column) ELSE PrepareIn(x, s, line, column) END;
    NewLabel(stay); NewLabel(isFalse);
    IF sense & wide THEN In64Branches(x, s, stay, "", FALSE); Jump(label)
    ELSIF sense THEN InBranches(x, s, stay, "", FALSE); Jump(label)
    ELSIF wide THEN In64Branches(x, s, isFalse, stay, TRUE); EmitLabel(isFalse); Jump(label)
    ELSE InBranches(x, s, isFalse, stay, TRUE); EmitLabel(isFalse); Jump(label)
    END;
    EmitLabel(stay)
  END JumpOnIn;

  (* To label when e, v IS T, is sense, by its tests (TagBranches) *)
  PROCEDURE JumpOnTypeTest(e: SyntaxTree.BinaryExprNode; label: ARRAY OF CHAR; sense: BOOLEAN);
    VAR rec: Types.RecordType; tag, r: Operand; stay, isFalse: ARRAY 16 OF CHAR;
  BEGIN
    tag := TypeTestTag(e, rec);
    IF rec = NIL THEN JumpOnValue(Fit(tag, 4, e.line, e.column), label, sense); RETURN END;
    r := TagRegister(tag, e.line, e.column);
    NewLabel(stay); NewLabel(isFalse);
    IF sense THEN TagBranches(r, rec, NIL, stay, "", FALSE, e.line, e.column); Jump(label)
    ELSE TagBranches(r, rec, NIL, isFalse, stay, TRUE, e.line, e.column); EmitLabel(isFalse); Jump(label)
    END;
    EmitLabel(stay)
  END JumpOnTypeTest;

  (* To label when ODD(arg) is sense, by BLBC or BLBS on arg's low
     longword *)
  PROCEDURE JumpOnOdd(arg: SyntaxTree.ExprNode; label: ARRAY OF CHAR; sense: BOOLEAN);
    VAR v: Operand; over: ARRAY 16 OF CHAR;
  BEGIN
    v := Expression(arg, NIL);
    NewLabel(over);
    IF IsQuad(v) & (v.kind = register) THEN
      IF sense THEN EmitBranch("BLBC", LowHalf(v), over) ELSE EmitBranch("BLBS", LowHalf(v), over) END
    ELSE
      v := Fit(v, 4, arg.line, arg.column);
      IF sense THEN EmitBranch("BLBC", v, over) ELSE EmitBranch("BLBS", v, over) END
    END;
    Release(v);
    Jump(label); EmitLabel(over)
  END JumpOnOdd;

  (* Whether e is a call of the predeclared ODD *)
  PROCEDURE IsOddCall(e: SyntaxTree.ExprNode): BOOLEAN;
  BEGIN
    RETURN (e IS SyntaxTree.DesignatorExprNode) & IsPredeclaredCall(e(SyntaxTree.DesignatorExprNode))
      & (e(SyntaxTree.DesignatorExprNode).designator.name^ = "ODD")
  END IsOddCall;

  PROCEDURE IsRelation(op: INTEGER): BOOLEAN;
  BEGIN
    RETURN (op = Lexer.equal) OR (op = Lexer.notEqual) OR (op = Lexer.less) OR (op = Lexer.lessEqual)
      OR (op = Lexer.greater) OR (op = Lexer.greaterEqual)
  END IsRelation;

  (* To label when the condition e is sense, without making its value:
     & and OR by jumps, ~ by the other sense *)
  PROCEDURE JumpOn(e: SyntaxTree.ExprNode; label: ARRAY OF CHAR; sense: BOOLEAN);
    VAR v: Types.Value; b: SyntaxTree.BinaryExprNode; x, y: Operand; skip: ARRAY 16 OF CHAR;
  BEGIN
    IF ConstantEvaluator.IsConstantExpr(e, scope) THEN
      v := ConstantEvaluator.Evaluate(e, scope);
      IF (v.kind = Types.boolValue) & (v.boolVal = sense) THEN Jump(label) END
    ELSIF (e IS SyntaxTree.UnaryExprNode) & (e(SyntaxTree.UnaryExprNode).op = Lexer.tilde) THEN
      JumpOn(e(SyntaxTree.UnaryExprNode).operand, label, ~sense)
    ELSIF e IS SyntaxTree.BinaryExprNode THEN
      b := e(SyntaxTree.BinaryExprNode);
      IF (b.op = Lexer.ampersand) & ~sense OR (b.op = Lexer.orKeyword) & sense THEN
        JumpOn(b.left, label, sense); JumpOn(b.right, label, sense)
      ELSIF (b.op = Lexer.ampersand) OR (b.op = Lexer.orKeyword) THEN
        NewLabel(skip);
        JumpOn(b.left, skip, ~sense); JumpOn(b.right, label, sense);
        EmitLabel(skip)
      ELSIF IsRelation(b.op) THEN
        (* left first: the order of a procedure's arguments is not defined *)
        x := Expression(b.left, NIL); y := Expression(b.right, NIL);
        JumpOnRelation(b.op, x, y, label, sense, b.line, b.column)
      ELSIF b.op = Lexer.inKeyword THEN
        x := Expression(b.left, NIL); y := Expression(b.right, NIL);
        IF Types.IsInteger(x.type) & Types.IsSet(y.type) THEN JumpOnIn(x, y, label, sense, b.line, b.column)
        ELSE JumpOnValue(Dummy(), label, sense)
        END
      ELSIF b.op = Lexer.isKeyword THEN
        JumpOnTypeTest(b, label, sense)
      ELSE
        JumpOnValue(Fit(Expression(e, NIL), 4, e.line, e.column), label, sense)
      END
    ELSIF IsOddCall(e) THEN
      JumpOnOdd(e(SyntaxTree.DesignatorExprNode).args, label, sense)
    ELSE
      (* BLBC's operand is a longword *)
      JumpOnValue(Fit(Expression(e, NIL), 4, e.line, e.column), label, sense)
    END
  END JumpOn;

  (* ---- Traps (the design's section 9) ---- *)

  (* POC_TRAP(code, module, line, column): the trap's code (the LLVM
     backend's exit status, which message in its high word: messageWord),
     the address of the module's name as a counted string, and the source
     position (decided with the user 2026-10-06). Under -trap-location two more,
     the counted strings of the module's file, L_FILE_NAME, and of the
     procedure, L_WHERE_<n>, one for each procedure that traps (section
     14, item 10). *)
  PROCEDURE Trap(code: LONGINT; line, column: INTEGER);
    VAR where: Where;
  BEGIN
    usesTrap := TRUE;
    IF trapLocation THEN
      IF whereLabel[0] = 0X THEN
        NEW(where); INC(whereCount);
        COPY("L_WHERE_", where.label); AppendInt(where.label, whereCount);
        IF procedureName[0] # 0X THEN COPY(procedureName, where.text)
        ELSE COPY(module.name^, where.text); Append(where.text, ", module body")
        END;
        where.next := NIL;
        IF wheres = NIL THEN wheres := where ELSE wheresLast.next := where END;
        wheresLast := where;
        COPY(where.label, whereLabel)
      END;
      Instruction1("PUSHAB", LabelRef(whereLabel));
      Instruction1("PUSHAB", LabelRef("L_FILE_NAME"))
    END;
    Instruction1("PUSHL", Literal(column));
    Instruction1("PUSHL", Literal(line));
    Instruction1("PUSHAB", LabelRef("L_MODULE_NAME"));
    (* a code with a message of its own in hexadecimal, ^X0001000E *)
    IF code >= messageWord THEN Instruction1("PUSHL", HexLiteral(code)) ELSE Instruction1("PUSHL", Literal(code)) END;
    IF trapLocation THEN Instruction2("CALLS", Literal(6), ExternalRef("POC_TRAP"))
    ELSE Instruction2("CALLS", Literal(4), ExternalRef("POC_TRAP"))
    END
  END Trap;

  (* ---- Statements ---- *)

  PROCEDURE ^ StatementSeq(s: SyntaxTree.StatementNode);

  (* x where it stays until it is released, so that it may be used again
     and again: an immediate as it is, a register, or a location that
     uses one, an element, moved to a slot of the frame, and a variable
     too when copy is set, its value to be kept although the variable
     changes *)
  PROCEDURE Hold(x: Operand; copy: BOOLEAN): Operand;
    VAR n, slot: INTEGER; held: Operand;
  BEGIN
    IF (x.kind = immediate)
       OR (x.kind = memory) & (x.baseOp = NIL) & (x.index = NIL) & ((x.slot >= 0) OR ~copy) THEN
      RETURN x
    END;
    IF IsWide(x.type) THEN n := 2 ELSE n := 1 END;
    slot := AllocateSlots(n);
    held := NewOperand(memory, x.type);
    held.offset := SlotOffset(slot, n); held.slot := slot; held.slots := n;
    MoveInto(x, held); Release(x);
    RETURN held
  END Hold;

  (* A use of a held operand, which Release leaves held *)
  PROCEDURE Use(x: Operand): Operand;
    VAR u: Operand;
  BEGIN
    NEW(u); u^ := x^; u.slot := -1; u.ownsBase := FALSE; u.ownsIndex := FALSE; u.nextLive := NIL;
    RETURN u
  END Use;

  PROCEDURE IfStatement(s: SyntaxTree.IfStatementNode);
    VAR b: SyntaxTree.IfBranchNode; next, end: ARRAY 16 OF CHAR; comment: ARRAY 32 OF CHAR; last: BOOLEAN;
  BEGIN
    NewLabel(end);
    b := s.branches;
    WHILE b # NIL DO
      IF b # s.branches THEN (* an ELSIF *)
        COPY("; line ", comment); AppendInt(comment, b.line); EmitComment(comment)
      END;
      last := (b.next = NIL) & (s.elseBody = NIL);
      IF last THEN COPY(end, next) ELSE NewLabel(next) END;
      JumpOn(b.condition, next, FALSE);
      StatementSeq(b.body);
      IF ~last THEN Jump(end); EmitLabel(next) END;
      b := b.next
    END;
    StatementSeq(s.elseBody);
    EmitLabel(end)
  END IfStatement;

  PROCEDURE WhileStatement(s: SyntaxTree.WhileStatementNode);
    VAR head, end: ARRAY 16 OF CHAR;
  BEGIN
    NewLabel(head); NewLabel(end);
    EmitLabel(head);
    JumpOn(s.condition, end, FALSE);
    StatementSeq(s.body);
    VaxInstructions.SetPosition(s.line, s.column); (* the loop's, not its body's last line *)
    Jump(head);
    EmitLabel(end)
  END WhileStatement;

  PROCEDURE RepeatStatement(s: SyntaxTree.RepeatStatementNode);
    VAR head: ARRAY 16 OF CHAR;
  BEGIN
    NewLabel(head);
    EmitLabel(head);
    StatementSeq(s.body);
    VaxInstructions.SetPosition(s.condition.line, s.condition.column);
    JumpOn(s.condition, head, FALSE)
  END RepeatStatement;

  PROCEDURE LoopStatement(s: SyntaxTree.LoopStatementNode);
    VAR head, end, saved: ARRAY 16 OF CHAR;
  BEGIN
    NewLabel(head); NewLabel(end);
    COPY(loopExit, saved); COPY(end, loopExit);
    EmitLabel(head);
    StatementSeq(s.body);
    Jump(head);
    EmitLabel(end);
    COPY(saved, loopExit)
  END LoopStatement;

  (* FOR v := low TO high BY step, as Oberon2.pdf 9.8 says, but ending
     before a step that would pass high (AGENTS.md, "FOR final value";
     section 20, proposal 8): v := low, then high evaluated once, before the
     loop - kept in a slot of the frame unless it is a constant, since even
     a variable may change in the body. The test is at the top, v > high
     (v < high for a negative step) leaving the loop, unsigned for a CARD.
     After the body the distance left, high - v counting up and v - high
     counting down, at v's width and so modulo 2^n, is compared unsigned
     with the step's size, and the loop ends when it is smaller, so that
     FOR i := 0 TO MAX(INTEGER) ends, and a CARD counts down to 0;
     otherwise v := v + step, wrapping as all integer arithmetic does, and
     the test at the top again, which matters only when the body moved v
     past high. v keeps the last value the body had.
     ACBx and AOBLEQ would do the step and the test in one instruction,
     but their branch is a word or a byte, which a long body would not
     reach (the design's section 3); Phase 18 can choose them. *)
  PROCEDURE ForStatement(s: SyntaxTree.ForStatementNode);
    VAR obj: SymbolTable.Object; v, start, limit, step, distance: Operand; stepValue: Types.Value;
        amount: LONGINT; head, end: ARRAY 16 OF CHAR; op: INTEGER; unsigned: Types.Type;
  BEGIN
    obj := SymbolTable.Find(scope, s.variable);
    IF (obj = NIL) OR (obj.class # SymbolTable.varClass) OR ~Types.IsInteger(obj.type) THEN RETURN END;
    v := Variable(obj, s.line, s.column);
    start := Expression(s.start, v);
    MoveInto(start, v); Release(start);
    limit := Expression(s.stop, NIL);
    IF limit.kind = immediate THEN limit.type := obj.type
    ELSE
      limit := Hold(Widen(limit, obj.type, s.line, s.column), TRUE)
    END;
    amount := 1;
    IF s.step # NIL THEN stepValue := ConstantEvaluator.Evaluate(s.step, scope); amount := stepValue.intVal END;
    IF amount > 0 THEN op := Lexer.greater ELSE op := Lexer.less END;
    unsigned := Types.CardOfBytes(SHORT(VaxTypes.Size(obj.type)));
    NewLabel(head); NewLabel(end);
    EmitLabel(head);
    JumpOnRelation(op, Use(v), Use(limit), end, TRUE, s.line, s.column);
    StatementSeq(s.body);
    VaxInstructions.SetPosition(s.line, s.column); (* the step is the loop's line *)
    IF IsQuad(v) THEN
      IF amount > 0 THEN distance := QuadAddSub(FALSE, unsigned, Use(limit), Use(v), NIL, s.line, s.column)
      ELSE distance := QuadAddSub(FALSE, unsigned, Use(v), Use(limit), NIL, s.line, s.column)
      END
    ELSIF amount > 0 THEN
      distance := Arithmetic("SUB", FALSE, unsigned, Use(limit), Use(v), NIL, s.line, s.column)
    ELSE
      distance := Arithmetic("SUB", FALSE, unsigned, Use(v), Use(limit), NIL, s.line, s.column)
    END;
    JumpOnRelation(Lexer.less, distance, Immediate(unsigned, ABS(amount)), end, TRUE, s.line, s.column);
    step := Immediate(obj.type, amount);
    IF IsQuad(v) THEN v := QuadAddSub(TRUE, obj.type, Use(v), step, v, s.line, s.column)
    ELSE v := Arithmetic("ADD", TRUE, obj.type, Use(v), step, v, s.line, s.column)
    END;
    Jump(head);
    EmitLabel(end);
    Release(limit); Release(v)
  END ForStatement;

  (* The integer value of a constant label *)
  PROCEDURE LabelValue(e: SyntaxTree.ExprNode): LONGINT;
    VAR v: Types.Value;
  BEGIN
    v := ConstantEvaluator.Evaluate(e, scope);
    IF v.kind = Types.charValue THEN RETURN ORD(v.charVal)
    ELSIF (v.kind = Types.stringValue) & (v.stringVal # NIL) THEN RETURN ORD(v.stringVal[0])
    ELSE RETURN v.intVal
    END
  END LabelValue;

  PROCEDURE LabelRange(l: SyntaxTree.CaseLabelNode; VAR low, high: LONGINT);
  BEGIN
    low := LabelValue(l.low);
    IF l.high = NIL THEN high := low ELSE high := LabelValue(l.high) END
  END LabelRange;

  (* Whether CASEx's table suits the labels: at least four values, filling
     at least half of the range they span, and not a quadword selector,
     for which there is no CASEQ *)
  PROCEDURE IsDense(s: SyntaxTree.CaseStatementNode; sel: Operand; VAR min, max: LONGINT): BOOLEAN;
    VAR c: SyntaxTree.CaseNode; l: SyntaxTree.CaseLabelNode; low, high, count: LONGINT; first: BOOLEAN;
  BEGIN
    count := 0; first := TRUE; min := 0; max := 0;
    c := s.cases;
    WHILE c # NIL DO
      l := c.labels;
      WHILE l # NIL DO
        LabelRange(l, low, high);
        IF high >= low THEN
          count := count + high - low + 1;
          IF first OR (low < min) THEN min := low END;
          IF first OR (high > max) THEN max := high END;
          first := FALSE
        END;
        l := l.next
      END;
      c := c.next
    END;
    RETURN ~IsQuad(sel) & (count >= 4) & (max - min + 1 <= 2 * count) & (max - min < 4096)
  END IsDense;

  (* The arm whose labels hold value, or NIL *)
  PROCEDURE ArmOf(s: SyntaxTree.CaseStatementNode; value: LONGINT; VAR index: INTEGER): SyntaxTree.CaseNode;
    VAR c: SyntaxTree.CaseNode; l: SyntaxTree.CaseLabelNode; low, high: LONGINT;
  BEGIN
    c := s.cases; index := 0;
    WHILE c # NIL DO
      l := c.labels;
      WHILE l # NIL DO
        LabelRange(l, low, high);
        IF (value >= low) & (value <= high) THEN RETURN c END;
        l := l.next
      END;
      c := c.next; INC(index)
    END;
    RETURN NIL
  END ArmOf;

  PROCEDURE ArmLabel(base, index: INTEGER; VAR label: ARRAY OF CHAR);
  BEGIN
    COPY("L_", label); AppendInt(label, base + index)
  END ArmLabel;

  (* CASE: the selector is tested first, and every arm's body follows,
     each ending in a jump to the end. Dense labels use CASEx, whose
     table of word displacements points at a JMP L^ to each arm (or to
     ELSE, for a value with no label), so that no body is out of its
     reach; otherwise a compare for each label. A value with no label and
     no ELSE traps (POC_TRAP, code 3, as on LLVM). *)
  PROCEDURE CaseStatement(s: SyntaxTree.CaseStatementNode);
    VAR sel: Operand; c: SyntaxTree.CaseNode; l: SyntaxTree.CaseLabelNode;
        arms, i, index: INTEGER; low, high, min, max, value: LONGINT;
        noLabel, end, table, stub, text: ARRAY 16 OF CHAR; op: ARRAY 8 OF CHAR;
  BEGIN
    sel := Hold(Expression(s.selector, NIL), FALSE);
    NewLabel(noLabel); NewLabel(end);
    arms := 0; c := s.cases;
    WHILE c # NIL DO INC(arms); c := c.next END;
    (* the arms' labels L_<base>..L_<base + arms - 1> *)
    i := nextLabel + 1; nextLabel := nextLabel + arms;
    IF IsDense(s, sel, min, max) THEN
      NewLabel(table);
      Op("CASE", Suffix(sel.type), "", op);
      Instruction3(op, Specifier(Use(sel)), Literal(min), Literal(max - min));
      EmitLabel(table);
      FOR value := min TO max DO
        IF ArmOf(s, value, index) = NIL THEN COPY(noLabel, stub)
        ELSE ArmLabel(i, index, stub); Append(stub, "S")
        END;
        EmitDirective1(".WORD", VaxInstructions.Difference(stub, table))
      END;
      Jump(noLabel);
      FOR index := 0 TO arms - 1 DO
        ArmLabel(i, index, stub); Append(stub, "S"); EmitLabel(stub);
        ArmLabel(i, index, stub); Jump(stub)
      END
    ELSE
      c := s.cases; index := 0;
      WHILE c # NIL DO
        ArmLabel(i, index, stub);
        l := c.labels;
        WHILE l # NIL DO
          LabelRange(l, low, high);
          IF low = high THEN
            JumpOnRelation(Lexer.equal, Use(sel), Immediate(sel.type, low), stub, TRUE, l.line, l.column)
          ELSE
            NewLabel(text);
            JumpOnRelation(Lexer.less, Use(sel), Immediate(sel.type, low), text, TRUE, l.line, l.column);
            JumpOnRelation(Lexer.lessEqual, Use(sel), Immediate(sel.type, high), stub, TRUE, l.line, l.column);
            EmitLabel(text)
          END;
          l := l.next
        END;
        c := c.next; INC(index)
      END;
      Jump(noLabel)
    END;
    Release(sel);
    c := s.cases; index := 0;
    WHILE c # NIL DO
      ArmLabel(i, index, stub); EmitLabel(stub);
      StatementSeq(c.body);
      Jump(end);
      c := c.next; INC(index)
    END;
    EmitLabel(noLabel);
    IF s.hasElse THEN StatementSeq(s.elseBody) ELSE Trap(3, s.line, s.column) END;
    EmitLabel(end)
  END CaseStatement;

  (* RETURN: a function's value in R0 as a longword (R0 and R1 for a
     HUGEINT), then RET *)
  PROCEDURE ReturnStatement(s: SyntaxTree.ReturnStatementNode);
    VAR v, r0: Operand;
  BEGIN
    IF (s.value # NIL) & (resultType # NIL) THEN
      v := Expression(s.value, NIL);
      IF IsReal(resultType) & (IsQuad(v) OR IsCardinal(v.type)) THEN
        v := AsReal(v, resultType, s.value.line, s.value.column)
      END;
      r0 := NewOperand(register, resultType); r0.reg := 0;
      IF IsWide(resultType) OR IsReal(resultType) THEN MoveInto(v, r0) ELSE MoveLong(v, r0) END;
      Release(v)
    END;
    Instruction0("RET")
  END ReturnStatement;

  PROCEDURE CallStatement(s: SyntaxTree.CallStatementNode);
    VAR x: Operand;
  BEGIN
    x := Call(s.designator, s.args, s.line, s.column);
    IF x # NIL THEN Release(x) END
  END CallStatement;

  (* WITH v: T1 DO S1 | ... ELSE S END, as on LLVM: each arm's test in
     turn (TagTest, on a VAR record parameter's hidden tag or the tag of
     the block v points to, NIL trapping 4), the first that holds runs
     its statements with v narrowed to its T, then to the end; with none,
     the ELSE part, or without one trap 6 at the WITH. *)
  PROCEDURE WithStatement(s: SyntaxTree.WithStatementNode);
    VAR g: SyntaxTree.WithGuardNode; obj: SymbolTable.Object; t: Types.Type; rec: Types.RecordType;
        tag, f: Operand; n: Narrowing; endLabel, next: ARRAY 16 OF CHAR;
  BEGIN
    NewLabel(endLabel);
    g := s.guards;
    WHILE g # NIL DO
      obj := Resolve(g.variableQualifier, g.variableName, s.line, s.column);
      t := NamedType(g.typeQualifier, g.typeName); rec := TargetRecord(t);
      IF (obj = NIL) OR (obj.class # SymbolTable.varClass) OR (rec = NIL) THEN
        Unsupported(s.line, s.column, "WITH on this variable or type"); RETURN
      END;
      tag := ParamTag(obj);
      IF tag # NIL THEN t := rec
      ELSE tag := PointerTag(Variable(obj, s.line, s.column), FALSE, s.line, s.column)
      END;
      f := TagTest(tag, rec, s.line, s.column);
      NewLabel(next); JumpOnValue(f, next, FALSE);
      NEW(n); n.obj := obj; n.type := t; n.next := narrowings; narrowings := n;
      StatementSeq(g.body);
      narrowings := n.next;
      Jump(endLabel); EmitLabel(next);
      g := g.next
    END;
    IF s.hasElse THEN StatementSeq(s.elseBody) ELSE Trap(6, s.line, s.column) END;
    EmitLabel(endLabel)
  END WithStatement;

  (* One statement, after a comment with its line *)
  PROCEDURE Statement(s: SyntaxTree.StatementNode);
    VAR comment: ARRAY 32 OF CHAR;
  BEGIN
    VaxInstructions.SetPosition(s.line, s.column);
    COPY("; line ", comment); AppendInt(comment, s.line);
    EmitComment(comment);
    WITH
      s: SyntaxTree.AssignStatementNode DO Assignment(s)
    | s: SyntaxTree.IfStatementNode DO IfStatement(s)
    | s: SyntaxTree.CaseStatementNode DO CaseStatement(s)
    | s: SyntaxTree.WhileStatementNode DO WhileStatement(s)
    | s: SyntaxTree.RepeatStatementNode DO RepeatStatement(s)
    | s: SyntaxTree.ForStatementNode DO ForStatement(s)
    | s: SyntaxTree.LoopStatementNode DO LoopStatement(s)
    | s: SyntaxTree.ExitStatementNode DO Jump(loopExit)
    | s: SyntaxTree.CallStatementNode DO CallStatement(s)
    | s: SyntaxTree.ReturnStatementNode DO ReturnStatement(s)
    | s: SyntaxTree.WithStatementNode DO WithStatement(s)
    ELSE Unsupported(s.line, s.column, "this statement")
    END
  END Statement;

  PROCEDURE StatementSeq(s: SyntaxTree.StatementNode);
  BEGIN
    WHILE s # NIL DO Statement(s); s := s.next END
  END StatementSeq;

  (* ---- The module ---- *)

  (* Imports and procedures, which this step cannot lower, each reported
     at its position *)
  (* ---- Procedures ---- *)

  (* Whether e is the bare name name *)
  PROCEDURE IsName(e: SyntaxTree.ExprNode; name: Names.Name): BOOLEAN;
    VAR d: SyntaxTree.Designator;
  BEGIN
    IF ~(e IS SyntaxTree.DesignatorExprNode) OR e(SyntaxTree.DesignatorExprNode).hasParens THEN RETURN FALSE END;
    d := e(SyntaxTree.DesignatorExprNode).designator;
    RETURN (d.qualifier = NIL) & (d.name = name)
  END IsName;

  PROCEDURE ^ ExprChanges(e: SyntaxTree.ExprNode; name: Names.Name): BOOLEAN;

  PROCEDURE ExprsChange(e: SyntaxTree.ExprNode; name: Names.Name): BOOLEAN;
  BEGIN
    WHILE e # NIL DO
      IF ExprChanges(e, name) THEN RETURN TRUE END;
      e := e.next
    END;
    RETURN FALSE
  END ExprsChange;

  PROCEDURE SelectorsChange(sel: SyntaxTree.Selector; name: Names.Name): BOOLEAN;
  BEGIN
    WHILE sel # NIL DO
      IF (sel IS SyntaxTree.IndexSelector) & ExprsChange(sel(SyntaxTree.IndexSelector).indices, name) THEN
        RETURN TRUE
      END;
      sel := sel.next
    END;
    RETURN FALSE
  END SelectorsChange;

  (* Whether a call of d with args may change name: name as the argument
     of a VAR parameter, the variable a predeclared procedure changes
     (INC(x)), or any argument of a procedure not of this module, which
     may change it (SYSTEM.ADR(x)) *)
  PROCEDURE CallChanges(d: SyntaxTree.Designator; args: SyntaxTree.ExprNode; name: Names.Name): BOOLEAN;
    VAR obj: SymbolTable.Object; p: Types.Param; a: SyntaxTree.ExprNode; t: Types.Type;
  BEGIN
    IF ExprsChange(args, name) OR SelectorsChange(d.selectors, name) THEN RETURN TRUE END;
    obj := NIL; t := NIL;
    IF d.qualifier = NIL THEN obj := SymbolTable.Find(scope, d.name) END;
    IF (obj # NIL) & (obj.class = SymbolTable.procClass) & (d.selectors = NIL) THEN t := obj.type
    ELSIF (obj # NIL) & (obj.class = SymbolTable.varClass) THEN t := StaticType(d, obj) (* a procedure value's *)
    END;
    a := args;
    IF IsProcedureType(t) THEN
      p := t(Types.ProcedureType).params;
      WHILE (p # NIL) & (a # NIL) DO
        IF p.isVar & IsName(a, name) THEN RETURN TRUE END;
        p := p.next; a := a.next
      END
    ELSIF (obj # NIL) & (obj.type = Types.PredeclaredProcedureType) THEN
      (* the predeclared procedures that change a variable: NEW, INC, DEC,
         INCL and EXCL their first argument, COPY its second *)
      IF Names.Equals(d.name, "COPY") & (a # NIL) THEN a := a.next
      ELSIF ~(Names.Equals(d.name, "NEW") OR Names.Equals(d.name, "INC") OR Names.Equals(d.name, "DEC") OR Names.Equals(d.name, "INCL") OR Names.Equals(d.name, "EXCL")) THEN
        a := NIL
      END;
      RETURN (a # NIL) & IsName(a, name)
    ELSE
      WHILE a # NIL DO
        IF IsName(a, name) THEN RETURN TRUE END;
        a := a.next
      END
    END;
    RETURN FALSE
  END CallChanges;

  (* Type tests rather than WITH, which voc 2.1.0 gets wrong when a
     procedure calls itself in one of its own branches (vishap-bugs 13,
     doc/developer/bootstrapping-with-voc.md) *)
  PROCEDURE ExprChanges(e: SyntaxTree.ExprNode; name: Names.Name): BOOLEAN;
    VAR de: SyntaxTree.DesignatorExprNode; be: SyntaxTree.BinaryExprNode; el: SyntaxTree.SetElementNode;
  BEGIN
    IF e = NIL THEN RETURN FALSE
    ELSIF e IS SyntaxTree.DesignatorExprNode THEN
      de := e(SyntaxTree.DesignatorExprNode);
      IF de.hasParens THEN RETURN CallChanges(de.designator, de.args, name) END;
      RETURN SelectorsChange(de.designator.selectors, name)
    ELSIF e IS SyntaxTree.BinaryExprNode THEN
      be := e(SyntaxTree.BinaryExprNode);
      RETURN ExprChanges(be.left, name) OR ExprChanges(be.right, name)
    ELSIF e IS SyntaxTree.UnaryExprNode THEN
      RETURN ExprChanges(e(SyntaxTree.UnaryExprNode).operand, name)
    ELSIF e IS SyntaxTree.SetExprNode THEN
      el := e(SyntaxTree.SetExprNode).elements;
      WHILE el # NIL DO
        IF ExprChanges(el.low, name) OR ExprChanges(el.high, name) THEN RETURN TRUE END;
        el := el.next
      END
    END;
    RETURN FALSE
  END ExprChanges;

  (* Whether the statements s may change the variable name, or take its
     address: for a value parameter, which is then copied on entry
     (decided 2026-10-06, section 7). Type tests, as ExprChanges. *)
  PROCEDURE Changes(s: SyntaxTree.StatementNode; name: Names.Name): BOOLEAN;
    VAR a: SyntaxTree.AssignStatementNode; call: SyntaxTree.CallStatementNode;
        ifs: SyntaxTree.IfStatementNode; b: SyntaxTree.IfBranchNode;
        cs: SyntaxTree.CaseStatementNode; c: SyntaxTree.CaseNode;
        ws: SyntaxTree.WhileStatementNode; rs: SyntaxTree.RepeatStatementNode;
        fs: SyntaxTree.ForStatementNode; with: SyntaxTree.WithStatementNode; g: SyntaxTree.WithGuardNode;
        changes: BOOLEAN;
  BEGIN
    changes := FALSE;
    WHILE ~changes & (s # NIL) DO
      IF s IS SyntaxTree.AssignStatementNode THEN
        a := s(SyntaxTree.AssignStatementNode);
        changes := (a.target.qualifier = NIL) & (a.target.name = name)
          OR SelectorsChange(a.target.selectors, name) OR ExprChanges(a.value, name)
      ELSIF s IS SyntaxTree.CallStatementNode THEN
        call := s(SyntaxTree.CallStatementNode);
        changes := CallChanges(call.designator, call.args, name)
      ELSIF s IS SyntaxTree.IfStatementNode THEN
        ifs := s(SyntaxTree.IfStatementNode); b := ifs.branches;
        WHILE ~changes & (b # NIL) DO
          changes := ExprChanges(b.condition, name) OR Changes(b.body, name); b := b.next
        END;
        changes := changes OR Changes(ifs.elseBody, name)
      ELSIF s IS SyntaxTree.CaseStatementNode THEN
        cs := s(SyntaxTree.CaseStatementNode);
        changes := ExprChanges(cs.selector, name) OR Changes(cs.elseBody, name);
        c := cs.cases;
        WHILE ~changes & (c # NIL) DO changes := Changes(c.body, name); c := c.next END
      ELSIF s IS SyntaxTree.WhileStatementNode THEN
        ws := s(SyntaxTree.WhileStatementNode);
        changes := ExprChanges(ws.condition, name) OR Changes(ws.body, name)
      ELSIF s IS SyntaxTree.RepeatStatementNode THEN
        rs := s(SyntaxTree.RepeatStatementNode);
        changes := Changes(rs.body, name) OR ExprChanges(rs.condition, name)
      ELSIF s IS SyntaxTree.ForStatementNode THEN
        fs := s(SyntaxTree.ForStatementNode);
        changes := (fs.variable = name) OR ExprChanges(fs.start, name) OR ExprChanges(fs.stop, name)
          OR Changes(fs.body, name)
      ELSIF s IS SyntaxTree.LoopStatementNode THEN
        changes := Changes(s(SyntaxTree.LoopStatementNode).body, name)
      ELSIF s IS SyntaxTree.ReturnStatementNode THEN
        changes := ExprChanges(s(SyntaxTree.ReturnStatementNode).value, name)
      ELSIF s IS SyntaxTree.WithStatementNode THEN
        with := s(SyntaxTree.WithStatementNode); g := with.guards;
        WHILE ~changes & (g # NIL) DO changes := Changes(g.body, name); g := g.next END;
        changes := changes OR Changes(with.elseBody, name)
      END;
      s := s.next
    END;
    RETURN changes
  END Changes;

  (* The DST record type of a variable of type t for the debugger
     (doc/developer/vax-object-language.md, section 16.7): a VAX data type
     by its size, DST$K_BOOL for a BOOLEAN; -1 for a type that is not
     described *)
  PROCEDURE DstType(t: Types.Type): INTEGER;
    VAR size: LONGINT;
  BEGIN
    size := VaxTypes.Size(t);
    IF t = Types.Boolean THEN RETURN dstBoolean
    ELSIF t = Types.Char THEN RETURN dtypeT
    ELSIF t = Types.Byte THEN RETURN dtypeBU
    ELSIF (t = Types.Address) OR (t = Types.Ptr) OR (t = Types.Card) THEN RETURN dtypeLU
    ELSIF t = Types.Real THEN RETURN dtypeF
    ELSIF t = Types.LongReal THEN RETURN dtypeG
    ELSIF IsCardinal(t) & (size = 1) THEN RETURN dtypeBU
    ELSIF IsCardinal(t) & (size = 2) THEN RETURN dtypeWU
    ELSIF IsCardinal(t) & (size = 4) THEN RETURN dtypeLU
    ELSIF IsCardinal(t) & (size = 8) THEN RETURN dtypeQU
    ELSIF Types.IsInteger(t) & (size = 1) THEN RETURN dtypeB
    ELSIF Types.IsInteger(t) & (size = 2) THEN RETURN dtypeW
    ELSIF Types.IsInteger(t) & (size = 4) THEN RETURN dtypeL
    ELSIF Types.IsInteger(t) & (size = 8) THEN RETURN dtypeQ
    ELSE RETURN -1
    END
  END DstType;

  PROCEDURE ^ DebugType(t: Types.Type): VaxImage.TypeSpec;

  (* The fields of rec, its base type's first, at the end of the record
     spec's for the debugger, their offsets whole's; a field of a type it
     does not describe left out *)
  PROCEDURE DebugFields(spec: VaxImage.TypeSpec; rec, whole: Types.RecordType);
    VAR f: Types.Field; type: VaxImage.TypeSpec;
  BEGIN
    IF (rec.baseType # NIL) & (rec.baseType IS Types.RecordType) THEN
      DebugFields(spec, rec.baseType(Types.RecordType), whole)
    END;
    f := rec.fields;
    WHILE f # NIL DO
      type := DebugType(f.type);
      IF (type # NIL) & (f.name # NIL) THEN VaxImage.AddField(spec, f.name^, VaxTypes.FieldOffset(whole, f), type) END;
      f := f.next
    END
  END DebugFields;

  (* The record rec for the debugger, the one the module's descriptions
     share, made the first time: named as declared, "P" for P's
     "P.base", nameless if it has no name of its own *)
  PROCEDURE DebugRecordOf(rec: Types.RecordType): VaxImage.TypeSpec;
    VAR d: DebugRecord; name: ARRAY 256 OF CHAR; i: INTEGER;
  BEGIN
    d := debugRecords;
    WHILE (d # NIL) & (d.rec # rec) DO d := d.next END;
    IF d = NIL THEN
      Names.GetText(rec.name, name);
      i := 0; WHILE (name[i] # 0X) & (name[i] # ".") DO INC(i) END;
      name[i] := 0X;
      NEW(d); d.rec := rec; d.spec := VaxImage.Record(name, VaxTypes.Size(rec)); d.next := debugRecords;
      debugRecords := d;
      DebugFields(d.spec, rec, rec)
    END;
    RETURN d.spec
  END DebugRecordOf;

  (* t for the debugger (section 16.8): a basic type as an atom, a SET or
     SET64 as a set, its parent a longword or a quadword, a record, a
     pointer to a record or a fixed array, a procedure, a fixed array; a
     pointer to an open array, which voc's block layout puts out of the
     debugger's reach, as the address it is; NIL for any other *)
  PROCEDURE DebugType(t: Types.Type): VaxImage.TypeSpec;
    VAR base: Types.Type; element: VaxImage.TypeSpec; a: Types.ArrayType;
  BEGIN
    IF DstType(t) >= 0 THEN RETURN VaxImage.Atom(DstType(t))
    ELSIF t = Types.Set THEN RETURN VaxImage.Set(32, dtypeL)
    ELSIF t = Types.Set64 THEN RETURN VaxImage.Set(64, dtypeQ)
    ELSIF IsProcedureType(t) THEN RETURN VaxImage.Procedure()
    ELSIF t IS Types.RecordType THEN RETURN DebugRecordOf(t(Types.RecordType))
    ELSIF t IS Types.PointerType THEN
      base := t(Types.PointerType).base;
      IF (base IS Types.ArrayType) & base(Types.ArrayType).isOpen THEN RETURN VaxImage.Atom(dtypeLU) END;
      element := DebugType(base);
      IF element = NIL THEN RETURN NIL END;
      RETURN VaxImage.Pointer(element)
    ELSIF (t IS Types.ArrayType) & ~t(Types.ArrayType).isOpen THEN
      a := t(Types.ArrayType);
      element := DebugType(a.elementType);
      IF element = NIL THEN RETURN NIL END;
      RETURN VaxImage.Array(element, a.length, VaxTypes.Size(a.elementType))
    ELSE RETURN NIL
    END
  END DebugType;

  (* l, a parameter or local variable, for the debugger: where it is, by
     FP or AP, at the end of the list from first to last; an open array
     its elements, through the address at FP or AP, and its lengths, at
     AP *)
  PROCEDURE DescribeLocal(l: Local; VAR first, last: Instruction);
    VAR type, element: VaxImage.TypeSpec; flags: LONGINT; d: Instruction;
  BEGIN
    IF ~describeForDebugger THEN RETURN END;
    IF OpenDims(l.obj.type) > 0 THEN
      element := DebugType(OpenBase(l.obj.type));
      IF element = NIL THEN RETURN END;
      type := VaxImage.OpenArray(element, OpenDims(l.obj.type), l.lenOffset, VaxTypes.Size(OpenBase(l.obj.type)))
    ELSE
      type := DebugType(l.obj.type);
      IF type = NIL THEN RETURN END
    END;
    IF l.where = inFrame THEN flags := onFP
    ELSIF l.where = inFrameAddress THEN flags := throughFP
    ELSIF l.where = byValue THEN flags := onAP
    ELSE flags := throughAP
    END;
    d := VaxInstructions.DataSymbol(l.obj.name^, type, flags, VaxInstructions.Number(l.offset));
    IF last = NIL THEN first := d ELSE last.next := d END;
    last := d
  END DescribeLocal;

  (* The constants declared from c on, for the debugger, each of at most
     a longword, at the end of the list from first to last: a string of
     one character as a CHAR, a REAL by its numeral, as RealConstant
     chooses it *)
  PROCEDURE DescribeConstants(c: SyntaxTree.ConstDeclNode; VAR first, last: Instruction);
    VAR obj: SymbolTable.Object; v: Types.Value; type: INTEGER; value: VaxInstructions.Item;
        d: Instruction; text: ARRAY 64 OF CHAR; ok: BOOLEAN; i: INTEGER;
  BEGIN
    IF ~describeForDebugger THEN RETURN END;
    WHILE c # NIL DO
      obj := SymbolTable.FindLocal(scope, c.name.name);
      value := NIL;
      IF (obj # NIL) & (obj.class = SymbolTable.constClass) & (obj.value # NIL) THEN
        v := obj.value; type := DstType(obj.type);
        IF (v.kind = Types.stringValue) & (v.stringVal[0] # 0X) & (v.stringVal[1] = 0X) THEN
          (* a string of one character, which is also a CHAR *)
          type := dtypeT; value := VaxInstructions.Number(ORD(v.stringVal[0]))
        ELSIF (type < 0) OR (VaxTypes.Size(obj.type) > 4) THEN
        ELSIF (v.kind = Types.intValue) & ~v.pattern THEN value := VaxInstructions.Number(v.intVal)
        ELSIF v.kind = Types.charValue THEN value := VaxInstructions.Number(ORD(v.charVal))
        ELSIF v.kind = Types.boolValue THEN
          IF v.boolVal THEN value := VaxInstructions.Number(1) ELSE value := VaxInstructions.Number(0) END
        ELSIF v.kind = Types.realValue THEN
          i := 0; IF v.realText # NIL THEN WHILE v.realText[i] # 0X DO INC(i) END END;
          IF (i > 0) & (i < realTextLength) THEN COPY(v.realText^, text)
          ELSE ModuleInterface.FormatReal(v.realVal, FALSE, text, ok)
          END;
          i := 0;
          WHILE text[i] # 0X DO IF text[i] = "D" THEN text[i] := "E" END; INC(i) END;
          NotHalfway(obj.type, text);
          value := VaxInstructions.RealNumeral(text)
        END
      END;
      IF value # NIL THEN
        d := VaxInstructions.DataSymbol(obj.name^, VaxImage.Atom(type), literalValue, value);
        IF last = NIL THEN first := d ELSE last.next := d END;
        last := d
      END;
      c := c.next
    END
  END DescribeConstants;

  (* size bytes of the frame for a local, aligned as MemoryLayout says, at
     most a longword (section 4): its offset from FP *)
  PROCEDURE NewLocal(obj: SymbolTable.Object; where: INTEGER; offset: LONGINT): Local;
    VAR l: Local; size, align: LONGINT;
  BEGIN
    NEW(l); l.obj := obj; l.where := where; l.copyFrom := 0; l.lenOffset := 0; l.tagOffset := 0;
    l.clear := TRUE;
    IF where = inFrameAddress THEN
      localSize := (localSize + 4 + 3) DIV 4 * 4;
      l.offset := -localSize
    ELSIF where = inFrame THEN
      size := VaxTypes.Size(obj.type); align := VaxTypes.Align(obj.type);
      IF align < 1 THEN align := 1 END;
      localSize := (localSize + size + align - 1) DIV align * align;
      l.offset := -localSize
    ELSE
      l.offset := offset
    END;
    l.next := locals; locals := l;
    RETURN l
  END NewLocal;

  (* A new body: no registers, slots or locals in use *)
  PROCEDURE BeginBody;
    VAR i: INTEGER;
  BEGIN
    first := NIL; last := NIL;
    free := {firstScratch .. lastScratch}; used := {}; live := NIL;
    FOR i := 0 TO maxSlots - 1 DO slotUsed[i] := FALSE END;
    frameSlots := 0; loopExit[0] := 0X;
    locals := NIL; localSize := 0; resultType := NIL; whereLabel[0] := 0X
  END BeginBody;

  (* "^M<R2,R3>", the registers R2..R5 the body writes, which the calling
     standard says a procedure saves (the design's section 7) *)
  PROCEDURE EntryRegisters(): SET;
  BEGIN
    RETURN used * {2 .. lastScratch}
  END EntryRegisters;

  (* The entry's copy of l, an open-array value parameter (section 14):
     its size, the product of its lengths and its base's size, in R0; that
     rounded up to longwords taken from SP, the copy's address kept in the
     frame at l's offset, and the bytes moved there (MoveCounted). A
     parameter's copy lasts until RET, which gives SP back. *)
  PROCEDURE CopyOpenParameter(l: Local);
    VAR d: INTEGER; size: LONGINT;
  BEGIN
    Instruction2("MOVL", Displaced(l.lenOffset, VaxInstructions.ap), Reg(0));
    FOR d := 1 TO OpenDims(l.obj.type) - 1 DO
      Instruction2("MULL2", Displaced(l.lenOffset + 4 * d, VaxInstructions.ap), Reg(0))
    END;
    size := VaxTypes.Size(OpenBase(l.obj.type));
    IF size # 1 THEN Instruction2("MULL2", Literal(size), Reg(0)) END;
    Instruction3("ADDL3", Literal(3), Reg(0), Reg(1));
    Instruction2("BICL2", Literal(3), Reg(1));
    Instruction2("SUBL2", Reg(1), Reg(VaxInstructions.sp));
    Instruction2("MOVL", Reg(VaxInstructions.sp), Displaced(l.offset, VaxInstructions.fp));
    MoveCounted(Reg(0), Displaced(l.copyFrom, VaxInstructions.ap), Displaced(l.offset, VaxInstructions.fp))
  END CopyOpenParameter;

  (* Whether a procedure nested in the one being generated needs obj, a
     variable of an enclosing procedure (section 14, item 8) *)
  PROCEDURE Needed(obj: SymbolTable.Object): BOOLEAN;
    VAR np: NestedProcedures.NestedProc; n: NestedProcedures.Need;
  BEGIN
    IF nestedRoot = NIL THEN RETURN FALSE END;
    np := nestedRoot.following;
    WHILE np # NIL DO
      n := np.needs;
      WHILE n # NIL DO
        IF n.obj = obj THEN RETURN TRUE END;
        n := n.next
      END;
      np := np.following
    END;
    RETURN FALSE
  END Needed;

  (* ---- Locals surely assigned before they are read (PLAN.md, item 21, H) ---- *)

  (* Every local starts at zero (Phase 11 D16), and the entry clears
     them; DefiniteAssignment finds the scalar ones it need not clear,
     those that every path through the body assigns before it reads them.
     Its state, a SET of definiteNames' indexes, is the locals surely
     assigned at a point; a use of one not in it, or one whose address is
     taken (SYSTEM.ADR, a VAR or read-only actual), goes into mustClear.
     A statement after which no path goes on (RETURN, EXIT, HALT) leaves
     every index assigned, so that the paths that do go on decide. Type
     tests rather than WITH, as ExprChanges. *)

  (* name's index in definiteNames, or -1 *)
  PROCEDURE DefiniteIndex(name: Names.Name): INTEGER;
    VAR i: INTEGER;
  BEGIN
    IF name = NIL THEN RETURN -1 END;
    i := 0;
    WHILE (i < definiteCount) & (definiteNames[i] # name) DO INC(i) END;
    IF i = definiteCount THEN RETURN -1 END;
    RETURN i
  END DefiniteIndex;

  (* The index of e, the bare name of one of definiteNames, or -1 *)
  PROCEDURE DefiniteBare(e: SyntaxTree.ExprNode): INTEGER;
    VAR d: SyntaxTree.Designator;
  BEGIN
    IF ~(e IS SyntaxTree.DesignatorExprNode) OR e(SyntaxTree.DesignatorExprNode).hasParens THEN RETURN -1 END;
    d := e(SyntaxTree.DesignatorExprNode).designator;
    IF (d.qualifier # NIL) OR (d.selectors # NIL) THEN RETURN -1 END;
    RETURN DefiniteIndex(d.name)
  END DefiniteBare;

  (* A use of name where the locals assigned are surely assigned *)
  PROCEDURE DefiniteUse(name: Names.Name; assigned: SET);
    VAR i: INTEGER;
  BEGIN
    i := DefiniteIndex(name);
    IF (i >= 0) & ~(i IN assigned) THEN INCL(mustClear, i) END
  END DefiniteUse;

  (* e as an actual whose address is taken *)
  PROCEDURE DefiniteAddressTaken(e: SyntaxTree.ExprNode);
    VAR i: INTEGER;
  BEGIN
    i := DefiniteBare(e);
    IF i >= 0 THEN INCL(mustClear, i) END
  END DefiniteAddressTaken;

  PROCEDURE ^ DefiniteExpr(e: SyntaxTree.ExprNode; assigned: SET);

  PROCEDURE DefiniteExprs(e: SyntaxTree.ExprNode; assigned: SET);
  BEGIN
    WHILE e # NIL DO DefiniteExpr(e, assigned); e := e.next END
  END DefiniteExprs;

  PROCEDURE DefiniteSelectors(sel: SyntaxTree.Selector; assigned: SET);
  BEGIN
    WHILE sel # NIL DO
      IF sel IS SyntaxTree.IndexSelector THEN DefiniteExprs(sel(SyntaxTree.IndexSelector).indices, assigned) END;
      sel := sel.next
    END
  END DefiniteSelectors;

  (* A call of d with args: SYSTEM.GET(a, v) assigns v, and after HALT no
     path goes on. What d is matters only when an actual is the bare name
     of one of definiteNames, or d may be HALT: else only the actuals are
     read, and d is not looked up *)
  PROCEDURE DefiniteCall(d: SyntaxTree.Designator; args: SyntaxTree.ExprNode; VAR assigned: SET);
    VAR obj, m: SymbolTable.Object; t: Types.Type; p: Types.Param; a: SyntaxTree.ExprNode; i: INTEGER;
        bare: BOOLEAN;
  BEGIN
    DefiniteUse(d.qualifier, assigned); DefiniteUse(d.name, assigned);
    DefiniteSelectors(d.selectors, assigned);
    bare := FALSE; a := args;
    WHILE (a # NIL) & ~bare DO bare := DefiniteBare(a) >= 0; a := a.next END;
    IF ~bare & ((d.qualifier # NIL) OR ~Names.Equals(d.name, "HALT")) THEN
      DefiniteExprs(args, assigned); RETURN
    END;
    obj := NIL; t := NIL;
    IF d.qualifier = NIL THEN obj := SymbolTable.Find(scope, d.name)
    ELSE
      m := SymbolTable.Find(scope, d.qualifier);
      IF (m # NIL) & (m.class = SymbolTable.moduleClass) THEN obj := SymbolTable.FindLocal(m.moduleScope, d.name) END
    END;
    IF (obj # NIL) & (obj.class = SymbolTable.procClass) & (d.selectors = NIL) THEN t := obj.type
    ELSIF (obj # NIL) & (obj.class = SymbolTable.varClass) THEN t := StaticType(d, obj) (* a procedure value's *)
    END;
    IF IsProcedureType(t) THEN
      p := t(Types.ProcedureType).params; a := args;
      WHILE a # NIL DO
        IF (p # NIL) & (p.isVar OR p.isReadOnly) THEN DefiniteAddressTaken(a) END;
        DefiniteExpr(a, assigned);
        IF p # NIL THEN p := p.next END;
        a := a.next
      END
    ELSIF (obj # NIL) & (obj.type = Types.PredeclaredProcedureType) THEN
      i := -1;
      IF (d.qualifier # NIL) & Names.Equals(d.name, "GET") & (args # NIL) & (args.next # NIL) THEN
        i := DefiniteBare(args.next)
      ELSIF (d.qualifier # NIL) & Names.Equals(d.name, "ADR") THEN
        a := args;
        WHILE a # NIL DO DefiniteAddressTaken(a); a := a.next END
      END;
      IF i >= 0 THEN DefiniteExpr(args, assigned); INCL(assigned, i)
      ELSE DefiniteExprs(args, assigned)
      END;
      IF (d.qualifier = NIL) & Names.Equals(d.name, "HALT") THEN assigned := {0 .. maxDefinite - 1} END
    ELSE
      (* not known: as if every actual were a VAR one *)
      a := args;
      WHILE a # NIL DO DefiniteAddressTaken(a); a := a.next END;
      DefiniteExprs(args, assigned)
    END
  END DefiniteCall;

  PROCEDURE DefiniteExpr(e: SyntaxTree.ExprNode; assigned: SET);
    VAR de: SyntaxTree.DesignatorExprNode; be: SyntaxTree.BinaryExprNode; el: SyntaxTree.SetElementNode;
        le: SyntaxTree.LiteralElementNode;
  BEGIN
    IF e = NIL THEN
    ELSIF e IS SyntaxTree.DesignatorExprNode THEN
      de := e(SyntaxTree.DesignatorExprNode);
      IF de.hasParens THEN DefiniteCall(de.designator, de.args, assigned)
      ELSE
        DefiniteUse(de.designator.qualifier, assigned); DefiniteUse(de.designator.name, assigned);
        DefiniteSelectors(de.designator.selectors, assigned)
      END
    ELSIF e IS SyntaxTree.BinaryExprNode THEN
      be := e(SyntaxTree.BinaryExprNode);
      DefiniteExpr(be.left, assigned); DefiniteExpr(be.right, assigned)
    ELSIF e IS SyntaxTree.UnaryExprNode THEN
      DefiniteExpr(e(SyntaxTree.UnaryExprNode).operand, assigned)
    ELSIF e IS SyntaxTree.SetExprNode THEN
      el := e(SyntaxTree.SetExprNode).elements;
      WHILE el # NIL DO DefiniteExpr(el.low, assigned); DefiniteExpr(el.high, assigned); el := el.next END
    ELSIF e IS SyntaxTree.StructuredLiteralNode THEN
      le := e(SyntaxTree.StructuredLiteralNode).elements;
      WHILE le # NIL DO DefiniteExpr(le.value, assigned); DefiniteExpr(le.high, assigned); le := le.next END
    END
  END DefiniteExpr;

  (* The statements s, assigned the locals surely assigned before them,
     and after them *)
  PROCEDURE DefiniteStatements(s: SyntaxTree.StatementNode; VAR assigned: SET);
    VAR a: SyntaxTree.AssignStatementNode; call: SyntaxTree.CallStatementNode;
        ifs: SyntaxTree.IfStatementNode; b: SyntaxTree.IfBranchNode;
        cs: SyntaxTree.CaseStatementNode; c: SyntaxTree.CaseNode;
        ws: SyntaxTree.WhileStatementNode; rs: SyntaxTree.RepeatStatementNode;
        fs: SyntaxTree.ForStatementNode; with: SyntaxTree.WithStatementNode; g: SyntaxTree.WithGuardNode;
        entry, branch, result: SET; i: INTEGER;
  BEGIN
    WHILE s # NIL DO
      IF s IS SyntaxTree.AssignStatementNode THEN
        a := s(SyntaxTree.AssignStatementNode);
        DefiniteSelectors(a.target.selectors, assigned); DefiniteExpr(a.value, assigned);
        i := -1;
        IF (a.target.qualifier = NIL) & (a.target.selectors = NIL) THEN i := DefiniteIndex(a.target.name) END;
        IF i >= 0 THEN INCL(assigned, i)
        ELSE DefiniteUse(a.target.qualifier, assigned); DefiniteUse(a.target.name, assigned)
        END
      ELSIF s IS SyntaxTree.CallStatementNode THEN
        call := s(SyntaxTree.CallStatementNode);
        DefiniteCall(call.designator, call.args, assigned)
      ELSIF s IS SyntaxTree.IfStatementNode THEN
        ifs := s(SyntaxTree.IfStatementNode); b := ifs.branches;
        entry := assigned; result := {0 .. maxDefinite - 1};
        WHILE b # NIL DO
          DefiniteExpr(b.condition, entry);
          branch := entry; DefiniteStatements(b.body, branch); result := result * branch;
          b := b.next
        END;
        branch := entry; DefiniteStatements(ifs.elseBody, branch);
        assigned := result * branch
      ELSIF s IS SyntaxTree.CaseStatementNode THEN
        cs := s(SyntaxTree.CaseStatementNode);
        DefiniteExpr(cs.selector, assigned);
        entry := assigned; result := {0 .. maxDefinite - 1};
        c := cs.cases;
        WHILE c # NIL DO
          branch := entry; DefiniteStatements(c.body, branch); result := result * branch;
          c := c.next
        END;
        (* no ELSE traps, but taken as an empty one *)
        branch := entry; DefiniteStatements(cs.elseBody, branch);
        assigned := result * branch
      ELSIF s IS SyntaxTree.WhileStatementNode THEN
        ws := s(SyntaxTree.WhileStatementNode);
        DefiniteExpr(ws.condition, assigned);
        branch := assigned; DefiniteStatements(ws.body, branch)
      ELSIF s IS SyntaxTree.RepeatStatementNode THEN
        rs := s(SyntaxTree.RepeatStatementNode);
        DefiniteStatements(rs.body, assigned); DefiniteExpr(rs.condition, assigned)
      ELSIF s IS SyntaxTree.ForStatementNode THEN
        fs := s(SyntaxTree.ForStatementNode);
        DefiniteExpr(fs.start, assigned); DefiniteExpr(fs.stop, assigned); DefiniteExpr(fs.step, assigned);
        branch := assigned; i := DefiniteIndex(fs.variable);
        IF i >= 0 THEN INCL(branch, i) END;
        DefiniteStatements(fs.body, branch)
      ELSIF s IS SyntaxTree.LoopStatementNode THEN
        branch := assigned; DefiniteStatements(s(SyntaxTree.LoopStatementNode).body, branch)
      ELSIF s IS SyntaxTree.WithStatementNode THEN
        with := s(SyntaxTree.WithStatementNode); g := with.guards;
        entry := assigned; result := {0 .. maxDefinite - 1};
        WHILE g # NIL DO
          DefiniteUse(g.variableQualifier, entry); DefiniteUse(g.variableName, entry);
          branch := entry; DefiniteStatements(g.body, branch); result := result * branch;
          g := g.next
        END;
        branch := entry; DefiniteStatements(with.elseBody, branch);
        assigned := result * branch
      ELSIF s IS SyntaxTree.ExitStatementNode THEN
        assigned := {0 .. maxDefinite - 1}
      ELSIF s IS SyntaxTree.ReturnStatementNode THEN
        DefiniteExpr(s(SyntaxTree.ReturnStatementNode).value, assigned);
        assigned := {0 .. maxDefinite - 1}
      END;
      s := s.next
    END
  END DefiniteStatements;

  (* Which of the declared locals of pd, a procedure being generated, the
     entry clears (LocalDesc.clear): every one of a procedure with a
     nested one, a pointer, record or array, or past the first
     maxDefinite; else only one DefiniteStatements finds may be read or
     have its address taken before it is surely assigned *)
  PROCEDURE DefiniteAssignment(pd: SyntaxTree.ProcDeclNode);
    VAR l: Local; t: Types.Type; i: INTEGER; assigned: SET;
  BEGIN
    IF (pd.declarations = NIL) OR (pd.declarations.procDecls # NIL) THEN RETURN END;
    definiteCount := 0; mustClear := {};
    l := locals;
    WHILE l # NIL DO
      t := l.obj.type;
      IF (l.where = inFrame) & (l.copyFrom = 0) & (definiteCount < maxDefinite) & IsSliceScalar(t)
         & ~(t IS Types.PointerType) & (t # Types.Ptr) THEN
        definiteNames[definiteCount] := l.obj.name; INC(definiteCount)
      END;
      l := l.next
    END;
    IF definiteCount = 0 THEN RETURN END;
    assigned := {};
    DefiniteStatements(pd.statements, assigned);
    l := locals;
    WHILE l # NIL DO
      IF (l.where = inFrame) & (l.copyFrom = 0) THEN
        i := DefiniteIndex(l.obj.name);
        IF (i >= 0) & ~(i IN mustClear) THEN l.clear := FALSE END
      END;
      l := l.next
    END
  END DefiniteAssignment;

  (* The next longwords of the frame the entry clears, low..high-1 below
     FP, from l on, which it leaves after them; FALSE when none is left.
     They are those of every declared local DefiniteAssignment left to
     clear, and of every temporary; a copied parameter is written after,
     so its bytes, and any padding, need none. locals runs from the
     lowest offset up, since NewLocal prepends each and the frame only
     grows, so the ranges come in order, and those that meet or overlap
     come as one; a local out of that order would only widen a range *)
  PROCEDURE NextClearedRange(VAR l: Local; VAR low, high: LONGINT): BOOLEAN;
    VAR lo, hi: LONGINT; found: BOOLEAN;
  BEGIN
    found := FALSE;
    WHILE l # NIL DO
      IF (l.where = inFrame) & (l.copyFrom = 0) & l.clear THEN
        lo := l.offset DIV 4 * 4; hi := (l.offset + VaxTypes.Size(l.obj.type) + 3) DIV 4 * 4;
        IF ~found THEN low := lo; high := hi; found := TRUE
        ELSIF lo <= high THEN
          IF lo < low THEN low := lo END;
          IF hi > high THEN high := hi END
        ELSE RETURN TRUE
        END
      END;
      l := l.next
    END;
    RETURN found
  END NextClearedRange;

  (* One procedure, appended to code: its entry - .ENTRY for an exported
     one, a local label and .WORD of the mask for a private or nested one
     (decided 2026-10-06, section 7) and always .ENTRY for a type-bound
     one, which an importer's ProcTab may name - the frame, its locals
     cleared, the parameters it may change copied, then the body; RET at
     the end, or, for a function, the "no RETURN" trap (code 12). A
     type-bound procedure's receiver is its first argument: a pointer, or
     a VAR record's address and then its tag (section 14, item 6). A
     nested procedure's hidden parameters follow its own, one group per
     variable of the enclosing procedures it needs, in its needs order:
     the variable's address, then its tag or its open dimensions' lengths
     as a parameter of its kind has them (item 8). bodyScope is the scope
     to generate the body in, title what its comment calls it. *)
  (* The defaults of the variables declarations declares whose types
     have field initializers (InitializeAt), in declaration order with
     the variable initializers, which lead statements (Phase 11 A23 and
     D17, as on LLVM): each variable's defaults before its own
     initializer, after those declared before it. The statements after
     the variable initializers; statements itself when no variable needs
     defaults *)
  PROCEDURE DeclarationInits(declarations: SyntaxTree.DeclSeqNode;
                             statements: SyntaxTree.StatementNode): SyntaxTree.StatementNode;
    VAR vd: SyntaxTree.VarDeclNode; nm: SyntaxTree.IdentDefNode; obj: SymbolTable.Object;
        s: SyntaxTree.StatementNode; x, r: Operand; any: BOOLEAN;
  BEGIN
    IF declarations = NIL THEN RETURN statements END;
    any := FALSE; vd := declarations.varDecls;
    WHILE vd # NIL DO
      nm := vd.names;
      WHILE nm # NIL DO
        obj := SymbolTable.FindLocal(scope, nm.name);
        IF (obj # NIL) & (obj.externalName = NIL) & Types.NeedsInit(obj.type) THEN any := TRUE END;
        nm := nm.next
      END;
      vd := vd.next
    END;
    IF ~any THEN RETURN statements END;
    vd := declarations.varDecls;
    WHILE vd # NIL DO
      nm := vd.names;
      WHILE nm # NIL DO
        obj := SymbolTable.FindLocal(scope, nm.name);
        IF (obj # NIL) & (obj.externalName = NIL) & Types.NeedsInit(obj.type) THEN
          x := Variable(obj, nm.line, nm.column);
          r := NewRegisterFrom(longword, 2, nm.line, nm.column); r.pinned := TRUE;
          AddressOf(x, r); Release(x);
          InitializeAt(r, obj.type, nm.line, nm.column);
          Release(r)
        END;
        nm := nm.next
      END;
      s := vd.initializers; nm := vd.names;
      WHILE (s # NIL) & (nm # NIL) DO Statement(s); s := s.next; nm := nm.next END;
      vd := vd.next
    END;
    s := statements;
    WHILE (s # NIL) & (s IS SyntaxTree.AssignStatementNode) & (s(SyntaxTree.AssignStatementNode).initializerLine # 0) DO
      s := s.next
    END;
    RETURN s
  END DeclarationInits;

  PROCEDURE Body(pd: SyntaxTree.ProcDeclNode; bodyScope: SymbolTable.Scope; pt: Types.ProcedureType;
                 needs: NestedProcedures.Need; symbol: VaxTypes.Symbol; global: BOOLEAN;
                 title, path: ARRAY OF CHAR);
    VAR p: Types.Param; section: SyntaxTree.FPSectionNode;
        id: SyntaxTree.IdentDefNode; vd: SyntaxTree.VarDeclNode; pobj: SymbolTable.Object; l: Local;
        bodyFirst, bodyLast, symbolsFirst, symbolsLast: Instruction; i: INTEGER; off: LONGINT;
        text: ARRAY 600 OF CHAR; op: ARRAY 8 OF CHAR;
        before: INTEGER; low, high: LONGINT;
  BEGIN
    before := unsupportedCount;
    BeginBody;
    symbolsFirst := NIL; symbolsLast := NIL;
    scope := bodyScope;
    resultType := pt.resultType;
    IF (resultType # NIL) & ~IsSliceScalar(resultType) THEN
      COPY("a function returning ", text); Types.Describe(resultType, text); AppendWhen(resultType, text);
      Unsupported(pd.line, pd.column, text)
    END;
    (* the parameters: n(AP), the n-th longword of the argument list; an
       open array's address, then a longword for each open dimension's
       length, and a VAR record's address, then its tag (section 14) *)
    p := pt.params; i := 1;
    IF pd.receiver # NIL THEN
      pobj := SymbolTable.FindLocal(scope, pd.receiver.name);
      IF pd.receiver.isVar THEN l := NewLocal(pobj, byReference, 4); l.tagOffset := 8; i := 3
      ELSIF Changes(pd.statements, pd.receiver.name) OR Needed(pobj) THEN
        l := NewLocal(pobj, inFrame, 0); l.copyFrom := 4; i := 2
      ELSE l := NewLocal(pobj, byValue, 4); i := 2
      END;
      DescribeLocal(l, symbolsFirst, symbolsLast)
    END;
    IF pd.formals # NIL THEN section := pd.formals.sections ELSE section := NIL END;
    WHILE section # NIL DO
      id := section.names;
      WHILE id # NIL DO
        pobj := SymbolTable.FindLocal(scope, id.name); l := NIL;
        IF ~IsParamType(p.type) THEN
          COPY("a parameter of type ", text); Types.Describe(p.type, text); AppendWhen(p.type, text);
          Unsupported(id.line, id.column, text)
        ELSIF OpenDims(p.type) > 0 THEN
          IF p.isVar OR p.isReadOnly THEN l := NewLocal(pobj, byReference, 4 * i)
          ELSE l := NewLocal(pobj, inFrameAddress, 0); l.copyFrom := 4 * i
          END;
          l.lenOffset := 4 * (i + 1);
          INC(i, OpenDims(p.type))
        ELSIF p.isVar OR p.isReadOnly & (IsWide(p.type) OR ~IsSliceScalar(p.type)) THEN
          l := NewLocal(pobj, byReference, 4 * i);
          IF HasTag(p, FALSE) THEN l.tagOffset := 4 * (i + 1); INC(i) END
        ELSIF IsWide(p.type) OR ~IsSliceScalar(p.type) OR Changes(pd.statements, id.name)
              OR Needed(pobj) THEN
          (* changed here, or perhaps by a nested procedure, whose hidden
             argument is its address: the argument list is read-only *)
          l := NewLocal(pobj, inFrame, 0); l.copyFrom := 4 * i
        ELSE
          l := NewLocal(pobj, byValue, 4 * i)
        END;
        IF l # NIL THEN DescribeLocal(l, symbolsFirst, symbolsLast) END;
        p := p.next; INC(i); id := id.next
      END;
      section := section.next
    END;
    (* a nested procedure's hidden parameters (section 14, item 8) *)
    WHILE needs # NIL DO
      IF ~IsParamType(needs.obj.type) THEN
        COPY("a variable of an enclosing procedure of type ", text); Types.Describe(needs.obj.type, text);
        AppendWhen(needs.obj.type, text);
        Unsupported(pd.line, pd.column, text)
      END;
      l := NewLocal(needs.obj, byReference, 4 * i); INC(i);
      IF OpenDims(needs.obj.type) > 0 THEN l.lenOffset := 4 * i; INC(i, OpenDims(needs.obj.type))
      ELSIF NeedHasTag(needs.obj) THEN l.tagOffset := 4 * i; INC(i)
      END;
      needs := needs.next
    END;
    (* the local variables *)
    IF pd.declarations # NIL THEN
      vd := pd.declarations.varDecls;
      WHILE vd # NIL DO
        id := vd.names;
        WHILE id # NIL DO
          pobj := SymbolTable.FindLocal(scope, id.name);
          IF (pobj = NIL) OR ~IsSliceType(pobj.type) THEN
            COPY("a variable of type ", text);
            IF pobj # NIL THEN Types.Describe(pobj.type, text); AppendWhen(pobj.type, text) END;
            Unsupported(id.line, id.column, text)
          ELSE
            l := NewLocal(pobj, inFrame, 0);
            DescribeLocal(l, symbolsFirst, symbolsLast)
          END;
          id := id.next
        END;
        vd := vd.next
      END;
      DescribeConstants(pd.declarations.constDecls, symbolsFirst, symbolsLast)
    END;
    localSize := (localSize + 3) DIV 4 * 4;
    DefiniteAssignment(pd);
    StatementSeq(DeclarationInits(pd.declarations, pd.statements));
    VaxInstructions.SetPosition(pd.endLine, pd.endColumn);
    IF resultType # NIL THEN Trap(12, pd.endLine, pd.endColumn) ELSE Instruction0("RET") END;
    scope := moduleScope;
    IF unsupportedCount > before THEN RETURN END;
    (* the entry, before the body *)
    bodyFirst := first; bodyLast := last; first := NIL; last := NIL;
    COPY("; PROCEDURE ", text);
    IF pd.receiver # NIL THEN Append(text, "("); Append(text, pd.receiver.typeName^); Append(text, ") ") END;
    Append(text, title); EmitComment(text);
    (* the entry is the declaration's line, for the traceback (step 5) *)
    VaxInstructions.SetPosition(pd.line, pd.column);
    Add(VaxInstructions.RoutineBegin(path));
    IF symbolsFirst # NIL THEN last.next := symbolsFirst; last := symbolsLast END;
    l := locals;
    WHILE NextClearedRange(l, low, high) DO
      IF high - low > clearByCLR THEN used := used + {2 .. 5} END (* MOVC5 *)
    END;
    l := locals;
    WHILE l # NIL DO
      IF (l.copyFrom # 0) & ~IsSliceScalar(l.obj.type) THEN used := used + {2 .. 5} END; (* MOVC3 *)
      l := l.next
    END;
    IF global THEN
      EmitDirective2(".ENTRY", VaxInstructions.Symbol(symbol, 0), VaxInstructions.Mask(EntryRegisters()))
    ELSE
      EmitLabel(symbol); EmitDirective1(".WORD", VaxInstructions.Mask(EntryRegisters()))
    END;
    IF localSize + 4 * frameSlots > 0 THEN
      Instruction2("SUBL2", Literal(localSize + 4 * frameSlots), Reg(VaxInstructions.sp))
    END;
    l := locals;
    WHILE NextClearedRange(l, low, high) DO
      IF high - low > clearByCLR THEN
        FillBytes(0, DeferredReg(VaxInstructions.sp), high - low, Displaced(low, VaxInstructions.fp))
      ELSE
        off := low;
        WHILE off <= high - 8 DO Instruction1("CLRQ", Displaced(off, VaxInstructions.fp)); off := off + 8 END;
        IF off < high THEN Instruction1("CLRL", Displaced(off, VaxInstructions.fp)) END
      END
    END;
    l := locals;
    WHILE l # NIL DO
      IF l.where = inFrameAddress THEN
        CopyOpenParameter(l)
      ELSIF (l.copyFrom # 0) & ~IsSliceScalar(l.obj.type) THEN
        CopyBytes(VaxTypes.Size(l.obj.type), VaxInstructions.Displacement(l.copyFrom, VaxInstructions.ap, TRUE),
          Displaced(l.offset, VaxInstructions.fp))
      ELSIF l.copyFrom # 0 THEN
        IF IsWide(l.obj.type) THEN
          Instruction2("MOVQ", VaxInstructions.Displacement(l.copyFrom, VaxInstructions.ap, TRUE),
            Displaced(l.offset, VaxInstructions.fp))
        ELSE
          Op("MOV", Suffix(l.obj.type), "", op);
          Instruction2(op, Displaced(l.copyFrom, VaxInstructions.ap), Displaced(l.offset, VaxInstructions.fp))
        END
      END;
      l := l.next
    END;
    Add(VaxInstructions.RoutineProlog());
    IF bodyFirst # NIL THEN last.next := bodyFirst; last := bodyLast END;
    Add(VaxInstructions.RoutineEnd());
    AddProcedure(first, last)
  END Body;

  (* A procedure of the module, and the procedures nested in it (section
     14, item 8): NestedProcedures.Analyze's tree of them, what each needs
     of the procedures enclosing it, each one's symbol, the root's full
     name and its path below the root, entered in the module's names, then
     the root generated, and after it each nested one, parents before
     their children, so that every procedure's code follows its parent's,
     as the traceback needs of the routines its records nest
     (doc/developer/vax-object-language.md, section 16.5) *)
  PROCEDURE ProcedureDecl(pd: SyntaxTree.ProcDeclNode);
    VAR obj: SymbolTable.Object; pt: Types.ProcedureType; symbol: VaxTypes.Symbol;
        typeObj: SymbolTable.Object; owner: Types.RecordType; method: Types.Method; global: BOOLEAN;
        rootScope: SymbolTable.Scope; np: NestedProcedures.NestedProc; ns: NestedSym;
        full, clash: ARRAY 3 * 256 + 3 OF CHAR; rootFull: ARRAY 3 * 256 + 3 OF CHAR;
        text: ARRAY 1200 OF CHAR; k, j: INTEGER;
  BEGIN
    IF pd.isForward OR pd.isExternal THEN RETURN END;
    IF pd.receiver # NIL THEN
      typeObj := SymbolTable.FindLocal(moduleScope, pd.receiver.typeName);
      IF typeObj = NIL THEN RETURN END;
      owner := TargetRecord(typeObj.type);
      IF owner = NIL THEN RETURN END;
      method := Types.FindOwnMethod(owner, pd.name.name);
      IF method = NIL THEN RETURN END;
      pt := method.procType; IF MethodSymbol(owner, method.name^, symbol) THEN END; global := TRUE;
      COPY(module.name^, rootFull); Append(rootFull, "."); Append(rootFull, owner.name^); Append(rootFull, ".");
      Append(rootFull, pd.name.name^);
      rootScope := SemanticActions.OpenProcedureBodyScope(pd, moduleScope, typeObj.type, pt)
    ELSE
      obj := SymbolTable.FindLocal(moduleScope, pd.name.name);
      IF (obj = NIL) OR ~(obj.type IS Types.ProcedureType) THEN RETURN END;
      pt := obj.type(Types.ProcedureType);
      VariableSymbol(obj, symbol); global := obj.exported;
      COPY(module.name^, rootFull); Append(rootFull, "."); Append(rootFull, pd.name.name^);
      rootScope := SemanticActions.OpenProcedureBodyScope(pd, moduleScope, NIL, pt)
    END;
    nestedRoot := NestedProcedures.Analyze(pd, rootScope);
    nestedSyms := NIL;
    (* <root's full name>.<Inner>...: np's path less the root's *)
    np := nestedRoot.following;
    WHILE np # NIL DO
      COPY(rootFull, full);
      j := 0; WHILE full[j] # 0X DO INC(j) END;
      k := 0; WHILE nestedRoot.pathName[k] # 0X DO INC(k) END;
      WHILE (np.pathName[k] # 0X) & (j < LEN(full) - 1) DO full[j] := np.pathName[k]; INC(j); INC(k) END;
      full[j] := 0X;
      NEW(ns); ns.np := np; ns.next := nestedSyms; nestedSyms := ns; COPY(full, ns.full);
      IF ~VaxTypes.Enter(names, full, ns.symbol, clash) THEN
        COPY(full, text); Append(text, " and "); Append(text, clash);
        Append(text, " have the same VAX symbol, "); Append(text, ns.symbol);
        Diagnostics.Error(np.decl.line, np.decl.column, text)
      END;
      np := np.following
    END;
    COPY(rootFull, procedureName);
    Body(pd, rootScope, pt, NIL, symbol, global, pd.name.name^, pd.name.name^);
    np := nestedRoot.following;
    WHILE np # NIL DO
      NestedSymbol(np, symbol);
      ns := nestedSyms; WHILE ns.np # np DO ns := ns.next END;
      COPY(ns.full, procedureName);
      (* its path for the traceback: a type-bound root's without the type *)
      k := 0; WHILE nestedRoot.pathName[k] # 0X DO INC(k) END;
      j := 0; WHILE pd.name.name[j] # 0X DO INC(j) END;
      k := k - j; j := 0;
      WHILE np.pathName[k] # 0X DO text[j] := np.pathName[k]; INC(j); INC(k) END;
      text[j] := 0X;
      Body(np.decl, np.scope, np.procType, np.needs, symbol, FALSE, np.pathName, text);
      np := np.following
    END;
    nestedRoot := NIL; nestedSyms := NIL; procedureName[0] := 0X;
    scope := moduleScope
  END ProcedureDecl;

  (* full, a global symbol module defines, entered in programNames: an
     error, at line and column, if another module's export has its symbol *)
  PROCEDURE EnterGlobal(full: ARRAY OF CHAR; line, column: INTEGER);
    VAR symbol: VaxTypes.Symbol; clash: ARRAY 2 * 256 + 2 OF CHAR; text: ARRAY 700 OF CHAR;
  BEGIN
    IF (programNames # NIL) & ~VaxTypes.Enter(programNames, full, symbol, clash) THEN
      COPY("module ", text); Append(text, module.name^); Append(text, ": ");
      Append(text, full); Append(text, " and "); Append(text, clash);
      Append(text, " have the same VAX symbol, "); Append(text, symbol);
      Append(text, ", in one program");
      Diagnostics.Error(line, column, text)
    END
  END EnterGlobal;

  (* Phase 17 step 1 (section 5.1, layer 2; section 18, proposal 7): the
     global symbols of a module poc does not write in this run, one from a
     library or given as its .sym, recomputed from what its .sym declares
     (its syntax tree and scope) and entered in programNames, by the rules
     the module's own generation followed: each exported variable and
     procedure, each type-bound procedure, <Module>.<Type>.<Procedure>,
     and the descriptor of each record type it declares, <Module>.<Type>
     or <Module>.<Type>.base. A .sym declares a procedure forward, with no
     body. TRUE if none has the symbol of a different full name there
     already; else FALSE, at the first, with full that name, clash the
     other and symbol theirs. A record type or type-bound procedure the
     .sym leaves out, one no importer can reach, is still caught at the
     link, where every build procedure makes LINK's MULDEF fatal (layer
     1). *)
  PROCEDURE EnterInterface*(mod: SyntaxTree.ModuleNode; modScope: SymbolTable.Scope;
                            VAR full, clash: ARRAY OF CHAR; VAR symbol: VaxTypes.Symbol): BOOLEAN;
    VAR vd: SyntaxTree.VarDeclNode; nm: SyntaxTree.IdentDefNode; p: SyntaxTree.ProcDeclNode;
        td: SyntaxTree.TypeDeclNode; obj: SymbolTable.Object; rec: Types.RecordType; base: Types.Type;
        name: ARRAY 256 OF CHAR;
  BEGIN
    IF (programNames = NIL) OR (mod.declarations = NIL) THEN RETURN TRUE END;
    vd := mod.declarations.varDecls;
    WHILE vd # NIL DO
      nm := vd.names;
      WHILE nm # NIL DO
        IF (nm.exportMark # SyntaxTree.exportNone) & (vd.externalConvention = NIL) THEN
          COPY(mod.name^, full); Append(full, "."); Append(full, nm.name^);
          IF ~VaxTypes.Enter(programNames, full, symbol, clash) THEN RETURN FALSE END
        END;
        nm := nm.next
      END;
      vd := vd.next
    END;
    td := mod.declarations.typeDecls;
    WHILE td # NIL DO
      obj := SymbolTable.FindLocal(modScope, td.name.name);
      rec := NIL; COPY(td.name.name^, name);
      IF (obj # NIL) & (obj.type # NIL) & (obj.type IS Types.RecordType) THEN
        rec := obj.type(Types.RecordType)
      ELSIF (obj # NIL) & (obj.type # NIL) & (obj.type IS Types.PointerType) THEN
        base := obj.type(Types.PointerType).base;
        IF (base # NIL) & (base IS Types.RecordType) THEN rec := base(Types.RecordType); Append(name, ".base") END
      END;
      IF (rec # NIL) & Names.Equals(rec.name, name) & Names.Equals(rec.moduleName, mod.name^) THEN
        COPY(mod.name^, full); Append(full, "."); Append(full, name);
        IF ~VaxTypes.Enter(programNames, full, symbol, clash) THEN RETURN FALSE END
      END;
      td := td.next
    END;
    p := mod.declarations.procDecls;
    WHILE p # NIL DO
      IF ~p.isExternal & ((p.name.exportMark # SyntaxTree.exportNone) OR (p.receiver # NIL)) THEN
        COPY(mod.name^, full); Append(full, ".");
        IF p.receiver # NIL THEN
          obj := SymbolTable.FindLocal(modScope, p.receiver.typeName); rec := NIL;
          IF obj # NIL THEN rec := TargetRecord(obj.type) END;
          IF rec # NIL THEN Append(full, rec.name^) ELSE Append(full, p.receiver.typeName^) END;
          Append(full, ".")
        END;
        Append(full, p.name.name^);
        IF ~VaxTypes.Enter(programNames, full, symbol, clash) THEN RETURN FALSE END
      END;
      p := p.next
    END;
    RETURN TRUE
  END EnterInterface;

  (* The descriptors of the record types the module names at its level
     (section 14, item 4), each in the list under the symbol of
     <Module>.<Type> - an anonymous record under a named pointer type is
     <Type>.base, as on LLVM - entered as a variable's is and global, since
     an importer may allocate one through any pointer type it can name,
     even one to a record it cannot (TYPE P* = POINTER TO R). *)
  PROCEDURE CollectDescriptors;
    VAR td: SyntaxTree.TypeDeclNode; obj: SymbolTable.Object; rec: Types.RecordType; base: Types.Type;
        name: ARRAY 256 OF CHAR; full, clash: ARRAY 2 * 256 + 2 OF CHAR; symbol: VaxTypes.Symbol;
        text: ARRAY 600 OF CHAR; d: TypeDescriptor;
  BEGIN
    IF module.declarations = NIL THEN RETURN END;
    td := module.declarations.typeDecls;
    WHILE td # NIL DO
      obj := SymbolTable.FindLocal(moduleScope, td.name.name);
      rec := NIL; COPY(td.name.name^, name);
      IF (obj # NIL) & (obj.type # NIL) & (obj.type IS Types.RecordType) THEN
        rec := obj.type(Types.RecordType)
      ELSIF (obj # NIL) & (obj.type # NIL) & (obj.type IS Types.PointerType) THEN
        base := obj.type(Types.PointerType).base;
        IF (base # NIL) & (base IS Types.RecordType) THEN rec := base(Types.RecordType); Append(name, ".base") END
      END;
      IF (rec # NIL) & Names.Equals(rec.name, name) & Names.Equals(rec.moduleName, module.name^) THEN
        COPY(module.name^, full); Append(full, "."); Append(full, name);
        IF ~VaxTypes.Enter(names, full, symbol, clash) THEN
          COPY(full, text); Append(text, " and "); Append(text, clash);
          Append(text, " have the same VAX symbol, "); Append(text, symbol);
          Diagnostics.Error(td.name.line, td.name.column, text)
        ELSE
          EnterGlobal(full, td.name.line, td.name.column);
          d := NewDescriptor(rec, NIL); COPY(symbol, d.label); d.global := TRUE
        END
      END;
      td := td.next
    END
  END CollectDescriptors;

  (* pd's body - its statements and its declarations, the procedures
     nested in it among them - dropped once ProcedureDecl has generated
     it, so that the collector need not trace it while the rest of the
     module is generated (PLAN.md, "Ongoing implementation enhancements"
     21, candidate 3): it was most of what the 400-procedure program kept
     live. What reads a procedure later (the module descriptor's commands,
     EnterInterface) reads only its heading, and the driver checks a
     module again before generating it and drops its tree once it is
     written (doc/developer/vms-memory.md, step 5), so nothing reads the
     body again. *)
  PROCEDURE ReleaseBody(pd: SyntaxTree.ProcDeclNode);
  BEGIN
    pd.statements := NIL; pd.declarations := NIL
  END ReleaseBody;

  (* The module's procedures: their symbols entered, two names with one
     symbol an error (section 5) - an external one's linkage name checked
     instead - then each generated, and its body dropped *)
  PROCEDURE Procedures;
    VAR p: SyntaxTree.ProcDeclNode; full, clash: ARRAY 3 * 256 + 3 OF CHAR; symbol: VaxTypes.Symbol;
        typeObj: SymbolTable.Object; owner: Types.RecordType;
        text: ARRAY 600 OF CHAR; convention: SyntaxTree.Ident;
  BEGIN
    IF module.declarations = NIL THEN RETURN END;
    p := module.declarations.procDecls;
    WHILE p # NIL DO
      IF p.isExternal THEN
        IF ~Names.Equals(p.externalConvention, "VMS") THEN
          COPY("an external [", text); AppendChar(text, 22X);
          Names.GetText(p.externalConvention, convention); Append(text, convention);
          AppendChar(text, 22X); Append(text, "] procedure (VAX/VMS takes ");
          AppendChar(text, 22X); Append(text, "VMS"); AppendChar(text, 22X); Append(text, ")");
          Unsupported(p.line, p.column, text)
        ELSE
          IF p.externalName # NIL THEN COPY(p.externalName^, full) ELSE COPY(p.name.name^, full) END;
          IF ~VaxTypes.IsValidExternalName(full) THEN
            Append(full, " is not a MACRO-32 symbol (letters, digits, _, $ and ., at most 31, not a digit first)");
            Diagnostics.Error(p.line, p.column, full)
          END
        END
      ELSIF ~p.isForward THEN
        COPY(module.name^, full); Append(full, ".");
        IF p.receiver # NIL THEN
          (* the record's name, as MethodSymbol, a pointer receiver's too *)
          typeObj := SymbolTable.FindLocal(moduleScope, p.receiver.typeName); owner := NIL;
          IF typeObj # NIL THEN owner := TargetRecord(typeObj.type) END;
          IF owner # NIL THEN Append(full, owner.name^) ELSE Append(full, p.receiver.typeName^) END;
          Append(full, ".")
        END;
        Append(full, p.name.name^);
        IF ~VaxTypes.Enter(names, full, symbol, clash) THEN
          COPY(full, text); Append(text, " and "); Append(text, clash);
          Append(text, " have the same VAX symbol, "); Append(text, symbol);
          Diagnostics.Error(p.line, p.column, text)
        ELSIF (p.name.exportMark # SyntaxTree.exportNone) OR (p.receiver # NIL) THEN
          EnterGlobal(full, p.line, p.column)
        END
      END;
      p := p.next
    END;
    p := module.declarations.procDecls;
    WHILE p # NIL DO ProcedureDecl(p); ReleaseBody(p); p := p.next END
  END Procedures;

  (* Every record reached from t that this module declares and the front
     end named (initPath), which another module may make too: wanted, so
     that its initialization procedure is defined, when it needs one *)
  PROCEDURE CollectInitRecords(t: Types.Type);
    VAR rec: Types.RecordType; e: InitRecord; f: Types.Field;
  BEGIN
    IF t = NIL THEN RETURN END;
    IF t IS Types.RecordType THEN
      rec := t(Types.RecordType);
      IF ~Names.Equals(rec.moduleName, module.name^) OR (rec.initPath[0] = 0X) THEN RETURN END;
      e := initRecords;
      WHILE (e # NIL) & (e.rec # rec) DO e := e.next END;
      IF e # NIL THEN RETURN END;
      e := InitRecordOf(rec); e.wanted := rec.needsInit;
      f := rec.fields;
      WHILE f # NIL DO CollectInitRecords(f.type); f := f.next END
    ELSIF t IS Types.ArrayType THEN
      CollectInitRecords(t(Types.ArrayType).elementType)
    ELSIF t IS Types.PointerType THEN
      CollectInitRecords(t(Types.PointerType).base)
    END
  END CollectInitRecords;

  (* The initialization procedure of e's record, as on LLVM: called with
     the record's address, 4(AP); its base type's procedure first, then
     each field of its own in order - one with an initializer assigned its
     own copy of it (AssignTo), in the scope the record was declared in;
     one whose type needs defaults given them (InitializeAt). A procedure
     like any other (section 7), .ENTRY for a record another module may
     make, a local label for one only this module can (-anon<n>) *)
  PROCEDURE InitProcedure(e: InitRecord);
    VAR rec: Types.RecordType; f: Types.Field; r, target: Operand; symbol: VaxTypes.Symbol;
        bodyFirst, bodyLast: Instruction; text: ARRAY 600 OF CHAR;
        outside: BOOLEAN;
  BEGIN
    rec := e.rec;
    outside := InitSymbol(rec, symbol, 0, 0);
    VaxInstructions.SetPosition(0, 0); (* each initializer's line, for the traceback *)
    BeginBody;
    scope := rec.declScope(SymbolTable.Scope);
    COPY(rec.moduleName^, procedureName); Append(procedureName, "."); Append(procedureName, rec.initPath);
    IF (rec.baseType # NIL) & (rec.baseType IS Types.RecordType) & rec.baseType(Types.RecordType).needsInit THEN
      r := NewRegisterFrom(longword, 2, 0, 0); r.pinned := TRUE; Instruction2("MOVL", Displaced(4, VaxInstructions.ap), Specifier(r));
      InitRecordAt(r, rec.baseType(Types.RecordType), 0, 0); Release(r)
    END;
    f := rec.fields;
    WHILE f # NIL DO
      IF (f.initializer # NIL) OR Types.NeedsInit(f.type) THEN
        IF f.initializer # NIL THEN
          COPY("; line ", text); AppendInt(text, f.initializer.line); EmitComment(text);
          VaxInstructions.SetPosition(f.initializer.line, f.initializer.column)
        END;
        r := NewRegisterFrom(longword, 2, 0, 0); r.pinned := TRUE; Instruction2("MOVL", Displaced(4, VaxInstructions.ap), Specifier(r));
        IF f.initializer # NIL THEN
          target := NewOperand(memory, f.type); target.baseOp := r; target.ownsBase := TRUE;
          target.offset := VaxTypes.FieldOffset(rec, f);
          AssignTo(target, f.initializer, f.initializer.line, f.initializer.column)
        ELSE
          Emit2("ADDL2", Immediate(longword, VaxTypes.FieldOffset(rec, f)), r);
          InitializeAt(r, f.type, 0, 0); Release(r)
        END
      END;
      f := f.next
    END;
    VaxInstructions.SetPosition(0, 0);
    Instruction0("RET");
    scope := moduleScope; procedureName[0] := 0X;
    bodyFirst := first; bodyLast := last; first := NIL; last := NIL;
    COPY("; the field initializers of ", text); Append(text, rec.moduleName^); Append(text, ".");
    Append(text, rec.initPath); EmitComment(text);
    Add(VaxInstructions.RoutineBegin(symbol));
    IF rec.initPath[0] # "-" THEN
      EmitDirective2(".ENTRY", VaxInstructions.Symbol(symbol, 0), VaxInstructions.Mask(EntryRegisters()))
    ELSE
      EmitLabel(symbol); EmitDirective1(".WORD", VaxInstructions.Mask(EntryRegisters()))
    END;
    IF 4 * frameSlots > 0 THEN
      Instruction2("SUBL2", Literal(4 * frameSlots), Reg(VaxInstructions.sp))
    END;
    Add(VaxInstructions.RoutineProlog());
    IF bodyFirst # NIL THEN last.next := bodyFirst; last := bodyLast END;
    Add(VaxInstructions.RoutineEnd());
    AddProcedure(first, last)
  END InitProcedure;

  (* Every initialization procedure wanted and not yet written, into the
     module's procedures; writing one can want more (InitSymbol). The
     body being generated, the module's, is kept *)
  PROCEDURE InitProcedures;
    VAR e: InitRecord; td: SyntaxTree.TypeDeclNode; obj: SymbolTable.Object;
        keepFirst, keepLast: Instruction; keepFree, keepUsed: SET; keepLive: Operand;
        keepSlots: SlotsInUse; keepFrame: INTEGER; keepLocals: Local; keepSize: LONGINT;
  BEGIN
    IF module.declarations # NIL THEN
      td := module.declarations.typeDecls;
      WHILE td # NIL DO
        obj := SymbolTable.FindLocal(moduleScope, td.name.name);
        IF obj # NIL THEN CollectInitRecords(obj.type) END;
        td := td.next
      END
    END;
    keepFirst := first; keepLast := last; keepFree := free; keepUsed := used; keepLive := live;
    keepSlots := slotUsed; keepFrame := frameSlots; keepLocals := locals; keepSize := localSize;
    LOOP
      e := initRecords;
      WHILE (e # NIL) & (~e.wanted OR e.emitted) DO e := e.next END;
      IF e = NIL THEN EXIT END;
      e.emitted := TRUE;
      InitProcedure(e)
    END;
    first := keepFirst; last := keepLast; free := keepFree; used := keepUsed; live := keepLive;
    slotUsed := keepSlots; frameSlots := keepFrame; locals := keepLocals; localSize := keepSize
  END InitProcedures;

  (* The module's variables in POC_DATA, each aligned as MemoryLayout
     says, an exported one a global symbol: FALSE, reported, if one is
     outside the slice or two have one symbol *)
  PROCEDURE WriteVariables(): BOOLEAN;
    VAR vd: SyntaxTree.VarDeclNode; nm: SyntaxTree.IdentDefNode; obj: SymbolTable.Object;
        full, clash: ARRAY 2 * 256 + 2 OF CHAR; symbol: VaxTypes.Symbol; text: ARRAY 600 OF CHAR;
        directive: ARRAY 8 OF CHAR; align: LONGINT; ok, header: BOOLEAN; convention: SyntaxTree.Ident;
        spec: VaxImage.TypeSpec;
  BEGIN
    ok := TRUE; header := FALSE;
    IF module.declarations = NIL THEN RETURN TRUE END;
    vd := module.declarations.varDecls;
    WHILE vd # NIL DO
      nm := vd.names;
      WHILE nm # NIL DO
        obj := SymbolTable.FindLocal(scope, nm.name);
        COPY(module.name^, full); Append(full, "."); Append(full, nm.name^);
        IF (obj # NIL) & (obj.externalConvention # NIL) THEN
          (* another object's storage, named as an external procedure is
             (Procedures): nothing here but the checks *)
          IF ~Names.Equals(obj.externalConvention, "VMS") THEN
            COPY("an external [", text); AppendChar(text, 22X);
            Names.GetText(obj.externalConvention, convention); Append(text, convention);
            AppendChar(text, 22X); Append(text, "] variable (VAX/VMS takes ");
            AppendChar(text, 22X); Append(text, "VMS"); AppendChar(text, 22X); Append(text, ")");
            Unsupported(nm.line, nm.column, text); ok := FALSE
          ELSIF ~IsSliceType(obj.type) THEN
            COPY("a variable of type ", text);
            Types.Describe(obj.type, text); AppendWhen(obj.type, text);
            Unsupported(nm.line, nm.column, text); ok := FALSE
          ELSIF ~VaxTypes.IsValidExternalName(obj.externalName^) THEN
            COPY(obj.externalName^, full);
            Append(full, " is not a MACRO-32 symbol (letters, digits, _, $ and ., at most 31, not a digit first)");
            Diagnostics.Error(nm.line, nm.column, full); ok := FALSE
          END
        ELSIF (obj = NIL) OR ~IsSliceType(obj.type) THEN
          COPY("a variable of type ", text);
          IF obj # NIL THEN Types.Describe(obj.type, text); AppendWhen(obj.type, text) END;
          Unsupported(nm.line, nm.column, text); ok := FALSE
        ELSIF ~VaxTypes.Enter(names, full, symbol, clash) THEN
          COPY(full, text); Append(text, " and "); Append(text, clash);
          Append(text, " have the same VAX symbol, "); Append(text, symbol);
          Diagnostics.Error(nm.line, nm.column, text); ok := FALSE
        ELSIF ok THEN
          IF obj.exported THEN EnterGlobal(full, nm.line, nm.column) END;
          IF ~header THEN
            EndLine; PutText("; the module's variables"); EndLine;
            Psect("POC_DATA", ""); header := TRUE
          END;
          PutText("; "); PutText(nm.name^); PutText(": ");
          text[0] := 0X; Types.Describe(obj.type, text); PutText(text);
          IF obj.exported THEN PutText(", exported") END;
          EndLine;
          align := VaxTypes.Align(obj.type);
          IF align = 2 THEN PutDirective1(".ALIGN", VaxInstructions.Keyword("WORD"))
          ELSIF align = 4 THEN PutDirective1(".ALIGN", VaxInstructions.Keyword("LONG"))
          ELSIF align = 8 THEN PutDirective1(".ALIGN", VaxInstructions.Keyword("QUAD"))
          END;
          PutSymbolLabel(symbol, obj.exported);
          IF describeForDebugger THEN
            spec := DebugType(obj.type);
            IF spec # NIL THEN
              AppendOut(VaxInstructions.DataSymbol(nm.name^, spec, staticAddress, VaxInstructions.Number(0)))
            END
          END;
          IF IsSliceScalar(obj.type) THEN
            Op(".BLK", Suffix(obj.type), "", directive);
            PutDirective1(directive, VaxInstructions.Number(1))
          ELSE
            PutDirective1(".BLKB", VaxInstructions.Number(VaxTypes.Size(obj.type)))
          END
        END;
        nm := nm.next
      END;
      vd := vd.next
    END;
    RETURN ok
  END WriteVariables;

  (* The module's root table in POC_DATA, L_ROOTS, when its variables hold
     pointers (section 15, proposal 9): the next table, which POC_ROOTS
     writes when the initializer registers it, the count, and the address
     of each pointer, flattened through records and arrays as a type
     descriptor's offsets are, as on LLVM (EmitRootTable); FALSE, and
     nothing written, if they hold none *)
  PROCEDURE WriteRoots(): BOOLEAN;
    VAR vd: SyntaxTree.VarDeclNode; nm: SyntaxTree.IdentDefNode; obj: SymbolTable.Object;
        total: LONGINT; count: INTEGER; symbol: VaxTypes.Symbol; list: Instruction;

    PROCEDURE Put(at: LONGINT);
    BEGIN
      IF count = 4 THEN count := 0 END;
      IF count = 0 THEN list := PutDirective(".ADDRESS") END;
      VaxInstructions.AddItem(list, VaxInstructions.Symbol(symbol, at));
      INC(count)
    END Put;

    PROCEDURE Offsets(t: Types.Type; at: LONGINT);
      VAR rec: Types.RecordType; f: Types.Field; arr: Types.ArrayType; i, size: LONGINT;
    BEGIN
      IF (t = NIL) OR (PointerCount(t) = 0) THEN RETURN
      ELSIF t IS Types.PointerType THEN Put(at)
      ELSIF t IS Types.ArrayType THEN
        arr := t(Types.ArrayType); size := VaxTypes.Size(arr.elementType);
        FOR i := 0 TO arr.length - 1 DO Offsets(arr.elementType, at + i * size) END
      ELSIF t IS Types.RecordType THEN
        rec := t(Types.RecordType);
        Offsets(rec.baseType, at);
        f := rec.fields;
        WHILE f # NIL DO Offsets(f.type, at + VaxTypes.FieldOffset(rec, f)); f := f.next END
      END
    END Offsets;

  BEGIN
    IF module.declarations = NIL THEN RETURN FALSE END;
    total := 0;
    vd := module.declarations.varDecls;
    WHILE vd # NIL DO
      nm := vd.names;
      WHILE nm # NIL DO
        obj := SymbolTable.FindLocal(scope, nm.name);
        (* an external variable is not a root, as on LLVM (CountRootSlots) *)
        IF (obj # NIL) & (obj.externalName = NIL) THEN total := total + PointerCount(obj.type) END;
        nm := nm.next
      END;
      vd := vd.next
    END;
    IF total = 0 THEN RETURN FALSE END;
    EndLine;
    PutText("; its root table, for the collector: the next table, the count,"); EndLine;
    PutText("; and the address of each pointer its variables hold"); EndLine;
    Psect("POC_DATA", "");
    PutDirective1(".ALIGN", VaxInstructions.Keyword("LONG"));
    PutLabel("L_ROOTS");
    PutDirective1(".LONG", VaxInstructions.Number(0));
    PutDirective1(".LONG", VaxInstructions.Number(total));
    count := 0;
    vd := module.declarations.varDecls;
    WHILE vd # NIL DO
      nm := vd.names;
      WHILE nm # NIL DO
        obj := SymbolTable.FindLocal(scope, nm.name);
        IF (obj # NIL) & (obj.externalName = NIL) THEN VariableSymbol(obj, symbol); Offsets(obj.type, 0) END;
        nm := nm.next
      END;
      vd := vd.next
    END;
    RETURN TRUE
  END WriteRoots;

  (* The n bytes of s: each run of printing characters .ASCII, delimited
     by a character not in it (MACRO 6, .ASCII: not a space, "=", ";" or
     "<"), any other byte, or a run with every delimiter in it, by .BYTE *)
  PROCEDURE WriteBytes(VAR s: ARRAY OF CHAR; n: LONGINT);
    VAR i, j, k: LONGINT; d: INTEGER; run: ARRAY 64 OF CHAR; list: Instruction;
        delimiters: ARRAY 16 OF CHAR; found: BOOLEAN;
  BEGIN
    COPY('/"|!#%&*+?@~', delimiters);
    i := 0;
    WHILE i < n DO
      j := 0;
      WHILE (i + j < n) & (j < 60) & (s[i + j] >= " ") & (s[i + j] <= "~") DO
        run[j] := s[i + j]; INC(j)
      END;
      run[j] := 0X;
      d := 0; found := FALSE;
      WHILE (j > 0) & ~found & (delimiters[d] # 0X) DO
        found := TRUE;
        FOR k := 0 TO j - 1 DO IF run[k] = delimiters[d] THEN found := FALSE END END;
        IF ~found THEN INC(d) END
      END;
      IF found THEN
        PutDirective1(".ASCII", VaxInstructions.String(run, delimiters[d]));
        i := i + j
      ELSE
        (* the bytes up to the next printing one, or the run *)
        IF j = 0 THEN
          WHILE (i + j < n) & ((s[i + j] < " ") OR (s[i + j] > "~")) DO INC(j) END
        END;
        WHILE j > 0 DO
          list := PutDirective(".BYTE"); k := 0;
          WHILE (k < j) & (k < 16) DO
            VaxInstructions.AddItem(list, VaxInstructions.Number(ORD(s[i + k]))); INC(k)
          END;
          i := i + k; j := j - k
        END
      END
    END
  END WriteBytes;

  (* c's bytes (WriteBytes), then .BYTE 0[n] to its size *)
  PROCEDURE WriteString(c: StringConstant);
    VAR n: LONGINT;
  BEGIN
    PutLabel(c.label);
    n := 0; WHILE (n < LEN(c.text^)) & (c.text[n] # 0X) DO INC(n) END;
    WriteBytes(c.text^, n);
    PutDirective1(".BYTE", VaxInstructions.Repeated(0, c.size - n))
  END WriteString;

  (* Zero bytes from at up to to, at left at to *)
  PROCEDURE PadTo(to: LONGINT; VAR at: LONGINT);
  BEGIN
    IF to > at THEN
      PutDirective1(".BYTE", VaxInstructions.Repeated(0, to - at));
      at := to
    END
  END PadTo;


  (* s, an integer literal, as a directive's item: its value, without "#" *)
  PROCEDURE LiteralItem(s: OperandSpecifier): DirectiveItem;
    VAR item: DirectiveItem;
  BEGIN
    IF s.form = VaxInstructions.hexadecimal THEN item := VaxInstructions.Hex(s.bits)
    ELSE item := VaxInstructions.Number(s.value)
    END;
    RETURN item
  END LiteralItem;

  (* v, a constant of the scalar type t (AssignedValue made it one of t,
     but an integer may stand for a real), as data: .BYTE, .WORD or .LONG,
     a quadword as two .LONGs, low first, as HalfText writes an immediate;
     a real as .F_FLOATING or .G_FLOATING of RealConstant's text, which
     MACRO rounds as it does an immediate; NIL as 0 *)
  PROCEDURE WriteScalar(t: Types.Type; v: Types.Value);
    VAR x: Operand; r: Types.Value; size, value: LONGINT; directive: ARRAY 16 OF CHAR;
  BEGIN
    size := VaxTypes.Size(t);
    IF IsReal(t) THEN
      NEW(r); r^ := v^; r.type := t;
      IF v.kind = Types.intValue THEN r.kind := Types.realValue; r.realVal := v.intVal; r.realText := NIL END;
      x := RealConstant(r, 0, 0);
      IF t = Types.Real THEN COPY(".F_FLOATING", directive) ELSE COPY(".G_FLOATING", directive) END;
      PutDirective1(directive, VaxInstructions.RealNumeral(x.realText^))
    ELSIF Types.IsSet(t) THEN
      PutDirective1(".LONG", VaxInstructions.Hex(v.setLow));
      IF size = 8 THEN PutDirective1(".LONG", VaxInstructions.Hex(v.setHigh)) END
    ELSE
      IF v.kind = Types.boolValue THEN IF v.boolVal THEN value := 1 ELSE value := 0 END
      ELSIF v.kind = Types.charValue THEN value := ORD(v.charVal)
      ELSIF v.kind = Types.stringValue THEN value := ORD(v.stringVal[0])
      ELSIF v.kind = Types.intValue THEN value := v.intVal
      ELSE value := 0 (* NIL *)
      END;
      IF size = 8 THEN x := Immediate(Types.HugeInt, value) ELSE x := Immediate(longword, value) END;
      IF (size = 4) OR (size = 8) THEN
        PutDirective1(".LONG", LiteralItem(HalfSpecifier(x, 0)));
        IF size = 8 THEN PutDirective1(".LONG", LiteralItem(HalfSpecifier(x, 1))) END
      ELSE
        IF size = 1 THEN PutDirective1(".BYTE", VaxInstructions.Number(value))
        ELSE PutDirective1(".WORD", VaxInstructions.Number(value))
        END
      END
    END
  END WriteScalar;

  PROCEDURE ^ WriteData(t: Types.Type; v: Types.Value; start: LONGINT; VAR at: LONGINT);

  (* rec's part of a record constant whose field values, its bases' first,
     start at fields, the record at start: each field at its offset;
     fields is left after them *)
  PROCEDURE WriteRecord(rec, whole: Types.RecordType; VAR fields: Types.Value;
                        start: LONGINT; VAR at: LONGINT);
    VAR f: Types.Field; v: Types.Value;
  BEGIN
    IF (rec.baseType # NIL) & (rec.baseType IS Types.RecordType) THEN
      WriteRecord(rec.baseType(Types.RecordType), whole, fields, start, at)
    END;
    f := rec.fields;
    WHILE f # NIL DO
      v := fields;
      IF fields # NIL THEN fields := fields.next END;
      WriteData(f.type, v, start + VaxTypes.FieldOffset(whole, f), at);
      f := f.next
    END
  END WriteRecord;

  (* v, a constant of type t, as data from start, the bytes before it from
     at, where the last one ended, zero; NIL, or nothing written, is zero
     too, which the next one or the end fills in *)
  PROCEDURE WriteData(t: Types.Type; v: Types.Value; start: LONGINT; VAR at: LONGINT);
    VAR e: Types.Value; arr: Types.ArrayType; i, n, size: LONGINT;
  BEGIN
    IF v = NIL THEN RETURN END;
    IF t IS Types.RecordType THEN
      e := v.elements;
      WriteRecord(t(Types.RecordType), t(Types.RecordType), e, start, at)
    ELSIF t IS Types.ArrayType THEN
      arr := t(Types.ArrayType); size := VaxTypes.Size(arr.elementType);
      IF v.kind = Types.stringValue THEN
        PadTo(start, at);
        n := 0; WHILE (n < LEN(v.stringVal^)) & (v.stringVal[n] # 0X) DO INC(n) END;
        WriteBytes(v.stringVal^, n); at := start + n
      ELSE
        e := v.elements; i := 0;
        WHILE e # NIL DO WriteData(arr.elementType, e, start + i * size, at); e := e.next; INC(i) END;
        IF v.fill # NIL THEN
          WHILE i < arr.length DO WriteData(arr.elementType, v.fill, start + i * size, at); INC(i) END
        END
      END
    ELSE
      PadTo(start, at);
      WriteScalar(t, v);
      at := start + VaxTypes.Size(t)
    END
  END WriteData;

  (* The structured constant c at its label, every byte of its type,
     aligned as a variable of it (.ALIGN QUAD, 8 the most any type needs) *)
  PROCEDURE WriteStructured(c: StructuredConstant);
    VAR at: LONGINT;
  BEGIN
    PutDirective1(".ALIGN", VaxInstructions.Keyword("QUAD"));
    PutLabel(c.label);
    at := 0;
    WriteData(c.type, c.value, 0, at);
    PadTo(VaxTypes.Size(c.type), at)
  END WriteStructured;

  (* s, at most its first 255 characters, as a counted string at label: a
     .BYTE of its length, then its bytes (WriteBytes) *)
  PROCEDURE WriteCounted(label, s: ARRAY OF CHAR);
    VAR n: LONGINT;
  BEGIN
    n := 0; WHILE (n < LEN(s)) & (n < 255) & (s[n] # 0X) DO INC(n) END;
    PutLabel(label);
    PutDirective1(".BYTE", VaxInstructions.Number(n));
    WriteBytes(s, n)
  END WriteCounted;

  (* The type descriptors in POC_ADDR, the section of the constants that
     hold addresses, so that POC_CONST stays shareable in a shareable image
     (section 18, proposal 5; defined here, with its attributes, as only a
     module with descriptors has it), in LLVM's layout with every field a
     longword (sections 14, items 4 and 6): a record's ProcTab, its type-
     bound procedures, slot i at -4(i+1) from the tag, the last slot first;
     the tag, the label, at size; then the extension level; the pointer
     count; the base types, the root first and the record's own last; the
     pointers' offsets, from the start of the record or of one element,
     flattened through records and fixed arrays. *)
  (* Before anything is written: the descriptors of every descriptor's base
     types made (RecordTagSymbol), so that a local one is listed, and the symbols
     of its ProcTab's procedures (MethodSymbol), so that another module's
     symbol is declared .EXTERNAL *)
  PROCEDURE ResolveAncestors;
    VAR d: TypeDescriptor; r: Types.Type; owner: Types.RecordType; m: Types.Method; i: INTEGER;
        symbol: VaxTypes.Symbol; outside: BOOLEAN;
  BEGIN
    d := descriptors;
    WHILE d # NIL DO
      IF d.rec # NIL THEN
        r := d.rec.baseType;
        WHILE r # NIL DO RecordTagSymbol(r(Types.RecordType), symbol, outside); r := r(Types.RecordType).baseType END;
        FOR i := 0 TO MethodSlots.MethodSlotCount(d.rec) - 1 DO
          m := MethodSlots.SlotMethod(d.rec, i, owner);
          IF MethodSymbol(owner, m.name^, symbol) THEN END
        END
      END;
      d := d.next
    END
  END ResolveAncestors;

  PROCEDURE WriteDescriptors;
    VAR d: TypeDescriptor; t: Types.Type; text: ARRAY 160 OF CHAR; count: INTEGER; list: Instruction;

    (* offset, a pointer's, to the .LONG line being made, eight to a line *)
    PROCEDURE Put(offset: LONGINT);
    BEGIN
      IF count = 8 THEN count := 0 END;
      IF count = 0 THEN list := PutDirective(".LONG") END;
      VaxInstructions.AddItem(list, VaxInstructions.Number(offset)); INC(count)
    END Put;

    (* BaseTypes: the descriptors of rec's base types, the root first, then
       its own (section 14, item 4); another module's by its symbol, which
       ResolveAncestors declared .EXTERNAL *)
    PROCEDURE BaseTypes(rec: Types.RecordType);
      VAR symbol: VaxTypes.Symbol; outside: BOOLEAN;
    BEGIN
      IF rec.baseType # NIL THEN BaseTypes(rec.baseType(Types.RecordType)) END;
      RecordTagSymbol(rec, symbol, outside);
      PutDirective1(".ADDRESS", VaxInstructions.Symbol(symbol, 0))
    END BaseTypes;

    (* rec's ProcTab, the last slot first, each procedure by its symbol,
       which ResolveAncestors declared .EXTERNAL if another module's *)
    PROCEDURE ProcTab(rec: Types.RecordType);
      VAR symbol: VaxTypes.Symbol; i: INTEGER; owner: Types.RecordType; m: Types.Method;
    BEGIN
      IF MethodSlots.MethodSlotCount(rec) > 0 THEN
        PutText("; its ProcTab, the last slot first (section 14, item 6)"); EndLine
      END;
      FOR i := MethodSlots.MethodSlotCount(rec) - 1 TO 0 BY -1 DO
        m := MethodSlots.SlotMethod(rec, i, owner);
        IF MethodSymbol(owner, m.name^, symbol) THEN END;
        PutDirective1(".ADDRESS", VaxInstructions.Symbol(symbol, 0))
      END
    END ProcTab;

    PROCEDURE Offsets(t: Types.Type; at: LONGINT);
      VAR rec: Types.RecordType; f: Types.Field; arr: Types.ArrayType; i, size: LONGINT;
    BEGIN
      IF (t = NIL) OR (PointerCount(t) = 0) THEN RETURN
      ELSIF t IS Types.PointerType THEN Put(at)
      ELSIF t IS Types.ArrayType THEN
        arr := t(Types.ArrayType); size := VaxTypes.Size(arr.elementType);
        FOR i := 0 TO arr.length - 1 DO Offsets(arr.elementType, at + i * size) END
      ELSIF t IS Types.RecordType THEN
        rec := t(Types.RecordType);
        Offsets(rec.baseType, at);
        f := rec.fields;
        WHILE f # NIL DO Offsets(f.type, at + VaxTypes.FieldOffset(rec, f)); f := f.next END
      END
    END Offsets;

  BEGIN
    IF descriptors = NIL THEN RETURN END;
    EndLine;
    PutText("; its type descriptors (section 14, item 4): size, extension level,"); EndLine;
    PutText("; pointer count, base types, pointer offsets"); EndLine;
    Psect("POC_ADDR", "PIC,NOSHR,NOWRT,NOEXE,LONG");
    d := descriptors;
    WHILE d # NIL DO
      IF d.rec # NIL THEN
        t := d.rec;
        IF d.rec.name # NIL THEN
          COPY("; ", text); Append(text, d.rec.moduleName^); Append(text, "."); Append(text, d.rec.name^)
        ELSE
          COPY("; ", text); Types.Describe(t, text); Append(text, ", declared in a procedure or inline")
        END
      ELSE
        t := d.elem;
        COPY("; an array's elements, ", text); Types.Describe(t, text)
      END;
      PutText(text); EndLine;
      PutDirective1(".ALIGN", VaxInstructions.Keyword("LONG"));
      IF d.rec # NIL THEN ProcTab(d.rec) END;
      PutSymbolLabel(d.label, d.global);
      PutDirective1(".LONG", VaxInstructions.Number(VaxTypes.Size(t)));
      IF d.rec # NIL THEN
        PutDirective1(".LONG", VaxInstructions.Number(ExtensionLevel(d.rec)))
      ELSE
        PutDirective1(".LONG", VaxInstructions.Number(0))
      END;
      PutDirective1(".LONG", VaxInstructions.Number(PointerCount(t)));
      IF d.rec # NIL THEN BaseTypes(d.rec) ELSE PutDirective1(".ADDRESS", VaxInstructions.Symbol(d.label, 0)) END;
      count := 0; Offsets(t, 0);
      d := d.next
    END
  END WriteDescriptors;

  (* Whether import names a module with code, an initializer to call:
     every one but SYSTEM *)
  PROCEDURE HasCode(import: SyntaxTree.ImportNode): BOOLEAN;
  BEGIN
    RETURN ~Names.Equals(import.moduleName, "SYSTEM")
  END HasCode;

  (* The symbols of the module's imports declared .EXTERNAL: each one's
     initializer, which the module's calls, and its key's, which the
     module refers to so that it links only with the object of the
     interface it was compiled against (section 5.1). FALSE, reported, for
     an import whose name is too long for <MODULE>_INIT. *)
  PROCEDURE DeclareImports(): BOOLEAN;
    VAR import: SyntaxTree.ImportNode; symbol: VaxTypes.Symbol; key: ARRAY 32 OF CHAR; ok: BOOLEAN;
  BEGIN
    ok := TRUE;
    import := module.imports;
    WHILE import # NIL DO
      IF HasCode(import) THEN
        IF VaxTypes.MakeInitSymbol(import.moduleName^, symbol) THEN AddExternal(symbol)
        ELSE
          Diagnostics.Error(import.line, import.column,
            "a VAX module's name is at most 26 characters, for its <MODULE>_INIT symbol");
          ok := FALSE
        END;
        IF ModuleInterface.KeyOf(import.moduleName^, key) THEN
          VaxTypes.MakeKeySymbol(key, symbol); AddExternal(symbol)
        END
      END;
      import := import.next
    END;
    RETURN ok
  END DeclareImports;

  (* ---- the module descriptor, for Modules (section 19.5) ---- *)

  (* A command: an exported procedure, not type-bound, with no parameters
     and no result, as on LLVM (IsCommand) *)
  PROCEDURE IsCommand(pd: SyntaxTree.ProcDeclNode): BOOLEAN;
  BEGIN
    RETURN ~pd.isExternal & ~pd.isForward & (pd.receiver = NIL)
      & (pd.name.exportMark # SyntaxTree.exportNone)
      & ((pd.formals = NIL) OR (pd.formals.sections = NIL) & (pd.formals.returnType = NIL))
  END IsCommand;

  (* The module's descriptor, L_MODULE_DESCRIPTOR in POC_DATA, in
     rtl/llvm's layout with every field a longword (proposal 2): the next
     descriptor, which POC_MODULE writes; the name's address; the number
     of imports, I, and of commands, C; the I imports' names; C pairs of
     a command's name and its procedure. The names are .ASCIZ in
     POC_CONST. *)
  PROCEDURE WriteModuleDescriptor;
    VAR import: SyntaxTree.ImportNode; pd: SyntaxTree.ProcDeclNode; imports, commands: INTEGER;
        label: ARRAY 32 OF CHAR; full: ARRAY 2 * 256 + 2 OF CHAR; symbol: VaxTypes.Symbol;

    PROCEDURE Name(label, name: ARRAY OF CHAR);
    BEGIN
      PutLabel(label);
      PutDirective1(".ASCIZ", VaxInstructions.String(name, "/"))
    END Name;

    PROCEDURE Numbered(prefix: ARRAY OF CHAR; n: INTEGER);
    BEGIN
      COPY(prefix, label); AppendInt(label, n)
    END Numbered;

  BEGIN
    EndLine;
    PutText("; its descriptor, for Modules (section 19.5): the next descriptor, the"); EndLine;
    PutText("; name, the numbers of imports and of commands, the imports' names, and"); EndLine;
    PutText("; each command's name and procedure"); EndLine;
    Psect("POC_CONST", "");
    Name("L_MD_NAME", module.name^);
    imports := 0; import := module.imports;
    WHILE import # NIL DO
      IF HasCode(import) THEN INC(imports); Numbered("L_MD_IMPORT_", imports); Name(label, import.moduleName^) END;
      import := import.next
    END;
    commands := 0;
    IF module.declarations # NIL THEN
      pd := module.declarations.procDecls;
      WHILE pd # NIL DO
        IF IsCommand(pd) THEN INC(commands); Numbered("L_MD_COMMAND_", commands); Name(label, pd.name.name^) END;
        pd := pd.next
      END
    END;
    Psect("POC_DATA", "");
    PutDirective1(".ALIGN", VaxInstructions.Keyword("LONG"));
    PutLabel("L_MODULE_DESCRIPTOR");
    PutDirective1(".LONG", VaxInstructions.Number(0));
    PutDirective1(".ADDRESS", VaxInstructions.Symbol("L_MD_NAME", 0));
    PutDirective1(".LONG", VaxInstructions.Number(imports));
    PutDirective1(".LONG", VaxInstructions.Number(commands));
    imports := 0; import := module.imports;
    WHILE import # NIL DO
      IF HasCode(import) THEN INC(imports); Numbered("L_MD_IMPORT_", imports); PutDirective1(".ADDRESS", VaxInstructions.Symbol(label, 0)) END;
      import := import.next
    END;
    commands := 0;
    IF module.declarations # NIL THEN
      pd := module.declarations.procDecls;
      WHILE pd # NIL DO
        IF IsCommand(pd) THEN
          INC(commands); Numbered("L_MD_COMMAND_", commands);
          COPY(module.name^, full); Append(full, "."); Append(full, pd.name.name^);
          VaxTypes.MakeSymbol(full, symbol);
          PutDirective2(".ADDRESS", VaxInstructions.Symbol(label, 0), VaxInstructions.Symbol(symbol, 0))
        END;
        pd := pd.next
      END
    END
  END WriteModuleDescriptor;

  (* CALLS #0 of each import's initializer, in the order of the IMPORT list,
     as on LLVM *)
  PROCEDURE CallImports;
    VAR import: SyntaxTree.ImportNode; symbol: VaxTypes.Symbol;
  BEGIN
    import := module.imports;
    WHILE import # NIL DO
      IF HasCode(import) & VaxTypes.MakeInitSymbol(import.moduleName^, symbol) THEN
        PutInstruction2("CALLS", Literal(0), ExternalRef(symbol))
      END;
      import := import.next
    END
  END CallImports;

  (* module as MACRO-32 lines, ModuleLines' (which VaxInstructions.PrintAll
     prints), and, when encodeAsWritten, encoded as they are written, for
     VaxEncoder.Finish; scope is its scope after checking, key its
     .sym's (ModuleInterface.KeyOf), or empty, carried in .IDENT so that a
     map or ANALYZE/OBJECT shows which .sym the object was built from, and
     in the symbol its importers refer to (section 5.1). The main module,
     isMain, also has the program's start, <MODULE>_MAIN, which .END
     names (section 6). FALSE, with nothing to rely on in the lines, if the module
     needs what the backend cannot lower yet or its name, or an import's,
     is too long for <MODULE>_INIT, or two of its names, or one of its
     and one it uses of an import, have one symbol (all reported). *)
  PROCEDURE GenerateModule*(m: SyntaxTree.ModuleNode; s: SymbolTable.Scope; key: ARRAY OF CHAR; isMain: BOOLEAN): BOOLEAN;
    VAR init, main, symbol: VaxTypes.Symbol; title: ARRAY VaxTypes.symbolLength + 1 OF CHAR;
        ident: ARRAY 40 OF CHAR;
        before, errorsBefore: INTEGER; ok, hasRoots: BOOLEAN; e: External; sc: StringConstant; st: StructuredConstant; where: Where;
        heapInit, stackBase: VaxTypes.Symbol; symbolsFirst, symbolsLast: Instruction;
        collectorItself: BOOLEAN;
  BEGIN
    module := m; scope := s; moduleScope := s; before := unsupportedCount;
    errorsBefore := Diagnostics.errorCount;
    names := VaxTypes.NewNameTable(); longword := VaxTypes.Longword(); narrowings := NIL;
    debugRecords := NIL;
    nextLabel := 0; usesTrap := FALSE; allocates := FALSE; procedureName[0] := 0X; wheres := NIL; whereCount := 0; externals := NIL; homes := NIL; strings := NIL; structureds := NIL; initRecords := NIL; anonymousInits := 0; code := NIL; codeLast := NIL;
    nestedRoot := NIL; nestedSyms := NIL;
    descriptors := NIL; descriptorCount := 0;
    out := NIL; outLast := NIL; outEncoded := NIL; NEW(pending, 256); pending[0] := 0X; pendingLength := 0;
    VaxInstructions.SetPosition(0, 0);
    IF ~VaxTypes.MakeInitSymbol(module.name^, init) THEN
      Diagnostics.Error(module.line, module.column,
        "a VAX module's name is at most 26 characters, for its <MODULE>_INIT symbol");
      RETURN FALSE
    END;
    ok := VaxTypes.MakeMainSymbol(module.name^, main);
    Uppercase(module.name^, title);
    IF key[0] = 0X THEN COPY("0000000000000000", ident) ELSE COPY(key, ident) END;
    PutText("; "); PutText(module.name^);
    PutText(", written by poc (doc/developer/vax-macro32-backend.md)"); EndLine;
    PutDirective1(".TITLE", VaxInstructions.Keyword(title));
    PutDirective1(".IDENT", VaxInstructions.String(ident, "/"));
    Psect("POC_CODE", "PIC,SHR,NOWRT,EXE,LONG");
    Psect("POC_CONST", "PIC,SHR,NOWRT,NOEXE,QUAD");
    Psect("POC_DATA", "NOPIC,NOSHR,WRT,NOEXE,QUAD");
    EndLine;
    PutText("; set once the module has been initialised"); EndLine;
    Psect("POC_DATA", "");
    PutLabel("L_INITIALISED");
    PutDirective1(".BLKB", VaxInstructions.Number(1));
    ok := WriteVariables();
    IF module.declarations # NIL THEN
      symbolsFirst := NIL; symbolsLast := NIL;
      DescribeConstants(module.declarations.constDecls, symbolsFirst, symbolsLast);
      PutLines(symbolsFirst)
    END;
    hasRoots := ok & WriteRoots();
    IF hasRoots THEN AddExternal("POC_ROOTS") END;
    IF withModules THEN AddExternal("POC_MODULE") END;
    IF encodeAsWritten THEN VaxEncoder.Begin END;
    EncodeOut; (* the header, before the procedures are encoded after it *)
    CollectDescriptors;
    Procedures;
    InitProcedures;
    BeginBody;
    StatementSeq(DeclarationInits(module.declarations, module.statements));
    InitProcedures;
    ResolveAncestors;
    IF ~DeclareImports() THEN ok := FALSE END;
    IF isMain THEN AddExternal(linesHandler) END;
    (* the program is the collector itself, whose initializer and
       SetStackBase are its own, not another module's (PLAN.md, "Ongoing bug
       fixing", 43) *)
    collectorItself := module.name^ = collectorModule;
    IF isMain & withCollector THEN
      IF VaxTypes.MakeInitSymbol(collectorModule, heapInit) & ~collectorItself THEN AddExternal(heapInit) END;
      VaxTypes.MakeSymbol("GarbageCollectedHeap.SetStackBase", stackBase);
      IF ~collectorItself THEN AddExternal(stackBase) END
    END;
    IF ~ok OR (unsupportedCount > before) OR (Diagnostics.errorCount > errorsBefore) THEN RETURN FALSE END;
    IF externals # NIL THEN
      EndLine;
      PutText("; the symbols it uses of other modules"); EndLine;
      e := externals;
      WHILE e # NIL DO PutDirective1(".EXTERNAL", VaxInstructions.Symbol(e.name, 0)); e := e.next END
    END;
    IF usesTrap THEN
      EndLine;
      PutText("; for traps: poc's runtime routine (Phase 16), and the module's name"); EndLine;
      PutDirective1(".EXTERNAL", VaxInstructions.Symbol("POC_TRAP", 0));
      Psect("POC_CONST", "");
      PutLabel("L_MODULE_NAME");
      PutDirective1(".ASCIC", VaxInstructions.String(module.name^, "/"));
      IF trapLocation THEN
        PutText("; -trap-location's: the module's file, and each procedure that traps"); EndLine;
        WriteCounted("L_FILE_NAME", Diagnostics.fileName);
        where := wheres;
        WHILE where # NIL DO WriteCounted(where.label, where.text); where := where.next END
      END
    END;
    IF strings # NIL THEN
      EndLine;
      PutText("; its string constants"); EndLine;
      Psect("POC_CONST", "");
      sc := strings;
      WHILE sc # NIL DO WriteString(sc); sc := sc.next END
    END;
    IF structureds # NIL THEN
      EndLine;
      PutText("; its structured constants"); EndLine;
      Psect("POC_CONST", "");
      st := structureds;
      WHILE st # NIL DO WriteStructured(st); st := st.next END
    END;
    WriteDescriptors;
    IF withModules THEN WriteModuleDescriptor END;
    IF encodeAsWritten THEN EncodeOut; VaxEncoder.PlaceAside END;
    IF code # NIL THEN
      EndLine;
      PutText("; the module's procedures"); EndLine;
      Psect("POC_CODE", "");
      PutLines(code);
      IF encodeAsWritten THEN outEncoded := outLast END (* encoded already *)
    END;
    EndLine;
    PutText("; the module's initializer: once only"); EndLine;
    Psect("POC_CODE", "");
    (* its entry is the module's line, its last RET none, for the traceback *)
    VaxInstructions.SetPosition(module.line, module.column);
    AppendOut(VaxInstructions.RoutineBegin(init));
    PutDirective2(".ENTRY", VaxInstructions.Symbol(init, 0), VaxInstructions.Mask(EntryRegisters()));
    IF (first = NIL) & (module.imports = NIL) & ~hasRoots & ~withModules THEN
      (* no body: a byte branch over the fixed 7 bytes to RET *)
      PutInstruction2("BLBS", LabelRef("L_INITIALISED"), LabelRef("L_DONE"));
      PutInstruction2("MOVB", Literal(1), LabelRef("L_INITIALISED"));
      PutLabel("L_DONE")
    ELSE
      (* the imports' initializers and the body are any length, so the
         branch is over RET instead *)
      PutInstruction2("BLBC", LabelRef("L_INITIALISED"), LabelRef("L_BODY"));
      PutInstruction0("RET");
      PutLabel("L_BODY");
      PutInstruction2("MOVB", Literal(1), LabelRef("L_INITIALISED"));
      IF hasRoots THEN
        PutInstruction1("PUSHAL", LabelRef("L_ROOTS"));
        PutInstruction2("CALLS", Literal(1), ExternalRef("POC_ROOTS"))
      END;
      CallImports;
      IF withModules THEN
        (* listed once its initialization has started, as on LLVM *)
        PutInstruction1("PUSHAL", LabelRef("L_MODULE_DESCRIPTOR"));
        PutInstruction2("CALLS", Literal(1), ExternalRef("POC_MODULE"))
      END;
      IF first # NIL THEN
        IF frameSlots > 0 THEN
          PutInstruction2("SUBL2", Literal(4 * frameSlots), Reg(VaxInstructions.sp))
        END;
        AppendOut(VaxInstructions.RoutineProlog());
        PutLines(first)
      END
    END;
    VaxInstructions.SetPosition(0, 0);
    PutInstruction0("RET");
    AppendOut(VaxInstructions.RoutineEnd());
    IF key[0] # 0X THEN
      EndLine;
      PutText("; the module's key, which its importers refer to"); EndLine;
      VaxTypes.MakeKeySymbol(key, symbol);
      AppendOut(VaxInstructions.Assignment(symbol, VaxInstructions.Number(0)))
    END;
    IF isMain THEN
      EndLine;
      PutText("; the program's start: the module's initializer, then SS$_NORMAL"); EndLine;
      PutText("; (first its frame's handler, POC_LINES_HANDLER: PLAN.md, bug 35)"); EndLine;
      IF withCollector THEN
        PutText("; (then the collector's, and the stack's base, its frame's: section 15)"); EndLine
      END;
      AppendOut(VaxInstructions.RoutineBegin(main));
      PutDirective2(".ENTRY", VaxInstructions.Symbol(main, 0), VaxInstructions.Mask({}));
      PutInstruction2("MOVAB", ExternalRef(linesHandler), DeferredReg(VaxInstructions.fp));
      IF withCollector & collectorItself THEN
        (* its own initializer sets the collector up, then the stack's base *)
        PutInstruction2("CALLS", Literal(0), LabelRef(init));
        PutInstruction1("PUSHL", Reg(VaxInstructions.fp));
        PutInstruction2("CALLS", Literal(1), LabelRef(stackBase))
      ELSE
        IF withCollector THEN
          PutInstruction2("CALLS", Literal(0), ExternalRef(heapInit));
          PutInstruction1("PUSHL", Reg(VaxInstructions.fp));
          PutInstruction2("CALLS", Literal(1), ExternalRef(stackBase))
        END;
        PutInstruction2("CALLS", Literal(0), LabelRef(init))
      END;
      PutInstruction2("MOVL", Literal(1), Reg(0));
      PutInstruction0("RET");
      AppendOut(VaxInstructions.RoutineEnd());
      EndLine;
      PutDirective1(".END", VaxInstructions.Symbol(main, 0))
    ELSE
      EndLine;
      AppendOut(VaxInstructions.Directive(".END"))
    END;
    EncodeOut;
    RETURN TRUE
  END GenerateModule;

  (* The lines of the module GenerateModule wrote last, for the encoder
     (PLAN.md Phase 18 step 3) or the printer; none when encodeAsWritten
     and not keepLines *)
  PROCEDURE ModuleLines*(): VaxInstructions.Line;
  BEGIN
    RETURN out
  END ModuleLines;

  (* What GenerateModule kept of the module it wrote last - its syntax
     tree and scope, its lines and the tables made from it - dropped,
     once the driver has written it (ModuleLines, VaxEncoder.Finish), so
     that the collector need not trace them while the next module is
     checked and generated, or while the program ends (PLAN.md, "Ongoing
     implementation enhancements" 21, candidate 4). The options and
     allocates, which the driver reads after, are kept. *)
  PROCEDURE ReleaseModule*;
  BEGIN
    module := NIL; scope := NIL; moduleScope := NIL; names := NIL;
    narrowings := NIL; debugRecords := NIL;
    first := NIL; last := NIL; out := NIL; outLast := NIL; outEncoded := NIL;
    code := NIL; codeLast := NIL; live := NIL;
    wheres := NIL; wheresLast := NIL; externals := NIL; homes := NIL;
    strings := NIL; structureds := NIL; initRecords := NIL; descriptors := NIL;
    nestedRoot := NIL; nestedSyms := NIL; locals := NIL; resultType := NIL
  END ReleaseModule;

BEGIN
  unsupportedCount := 0; programNames := NIL;
  two31 := 2147483647; INC(two31); two32 := two31 * 2
END VaxCodeGenerator.
