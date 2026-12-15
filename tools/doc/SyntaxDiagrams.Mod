MODULE SyntaxDiagrams;
(* The Reference Guide's appendices on syntax (PLAN.md, "Ongoing
   implementation enhancements", item 26), made from a grammar in EBNF on
   standard input, as doc/syntax/tokens.ebnf and syntax.ebnf are written:
   productions in the style of Oberon2.pdf's Appendix B, each followed by
   any number of comments, "(* Extension: <title> *)" or "(* Extensions:
   <title>; <title> *)", the title that of a section of the guide; a
   comment before the first production says what the file is and is left
   out. "<<" and ">>" outside strings mark what poc adds to the report: a
   factor, "<< ... >>", or alternatives added to a choice, "<<| a | b>>".

   Standard output has four parts, each after a line of its own, for
   tools/syntax-diagrams to take apart:

     === ebnf           the productions and their comments, as written
                        but without the marks, for Appendix A
     === diagrams       for each production, Markdown for Appendix B: a
                        heading, the production, a link to each extension
                        and the diagram
     === svg <name>     a production's railroad diagram, as SVG, for
                        doc/syntax/<name>.svg; one part for each
     === end

   A diagram is laid out as in Tab Atkins's railroad-diagrams: every part
   has a width, how far it reaches above the line it is entered on (up),
   how far below the line it leaves on (down), and how far below the
   entry its exit is (height), which is not zero only for a sequence too
   wide for the page, broken into rows (a stack). A choice puts its first
   alternative on the line and the others below; an option has its way
   around above the item, a repetition that too and its way back below.
   What poc adds is drawn dashed, in a second colour. *)

  IMPORT In, Out, Err;

  CONST
    sourceSize = 100000;
    textSize = 4096;

    (* the kinds of node *)
    terminal = 0; nonterminal = 1; skip = 2; sequence = 3; choice = 4;
    optional = 5; repetition = 6; stack = 7;

    (* the kinds of token *)
    nameToken = 0; stringToken = 1; symbolToken = 2; commentToken = 3;
    endToken = 4;

    (* the layout, in pixels *)
    characterWidth = 8; boxPadding = 10; halfBoxHeight = 11;
    radius = 10; verticalSpace = 8; gap = 10;
    maximumWidth = 640; margin = 10; markerLength = 20;
    maximumAlternatives = 32;

  TYPE
    Name = ARRAY 64 OF CHAR;
    Text = ARRAY textSize OF CHAR;

    Node = POINTER TO NodeDesc;
    NodeDesc = RECORD
      kind: INTEGER;
      isExtension: BOOLEAN;
      text: Name;            (* a terminal's or nonterminal's *)
      first: Node;           (* the parts of anything else *)
      next: Node;            (* the next part of the same whole *)
      width, up, down, height: INTEGER
    END;

    Production = POINTER TO ProductionDesc;
    ProductionDesc = RECORD
      name: Name;
      root: Node;
      start, finish: LONGINT;  (* source[start..finish - 1], name to period *)
      comments: Text;        (* the comments' contents, each ended by 0AX *)
      next: Production
    END;

  VAR
    source: ARRAY sourceSize OF CHAR;
    sourceLength: LONGINT;
    position: LONGINT;           (* where the scanner reads next *)
    tokenKind: INTEGER;
    tokenText: Name;
    tokenStart: LONGINT;
    productions, lastProduction: Production;

  (* ---- Strings ---- *)

  PROCEDURE Length(s: ARRAY OF CHAR): INTEGER;
    VAR i: INTEGER;
  BEGIN
    i := 0;
    WHILE (i < LEN(s)) & (s[i] # 0X) DO INC(i) END;
    RETURN i
  END Length;

  PROCEDURE Max(a, b: INTEGER): INTEGER;
  BEGIN
    IF a > b THEN RETURN a ELSE RETURN b END
  END Max;

  PROCEDURE Append(VAR s: ARRAY OF CHAR; t: ARRAY OF CHAR);
    VAR i, j: INTEGER;
  BEGIN
    i := Length(s); j := 0;
    WHILE (t[j] # 0X) & (i < LEN(s) - 1) DO s[i] := t[j]; INC(i); INC(j) END;
    s[i] := 0X
  END Append;

  PROCEDURE IsLetter(ch: CHAR): BOOLEAN;
  BEGIN
    RETURN (ch >= "a") & (ch <= "z") OR (ch >= "A") & (ch <= "Z")
  END IsLetter;

  PROCEDURE IsDigit(ch: CHAR): BOOLEAN;
  BEGIN
    RETURN (ch >= "0") & (ch <= "9")
  END IsDigit;

  (* a keyword of Oberon, as the grammar writes one: capital letters *)
  PROCEDURE IsKeyword(name: ARRAY OF CHAR): BOOLEAN;
    VAR i: INTEGER;
  BEGIN
    i := 0;
    WHILE (name[i] >= "A") & (name[i] <= "Z") DO INC(i) END;
    RETURN name[i] = 0X
  END IsKeyword;

  (* ---- Input and errors ---- *)

  PROCEDURE ReadSource;
    VAR ch: CHAR;
  BEGIN
    In.Open;
    sourceLength := 0;
    In.Char(ch);
    WHILE In.Done DO
      IF sourceLength = sourceSize THEN
        Err.String("syntax-diagrams: the grammar is too long"); Err.Ln; HALT(1)
      END;
      source[sourceLength] := ch; INC(sourceLength);
      In.Char(ch)
    END
  END ReadSource;

  PROCEDURE Fail(message: ARRAY OF CHAR);
    VAR i, line: LONGINT;
  BEGIN
    line := 1;
    FOR i := 0 TO tokenStart - 1 DO
      IF source[i] = 0AX THEN INC(line) END
    END;
    Err.String("syntax-diagrams: line "); Err.Int(line, 0);
    Err.String(": "); Err.String(message); Err.Ln;
    HALT(1)
  END Fail;

  (* ---- Scanner ---- *)

  PROCEDURE NextToken;
    VAR ch, quote: CHAR; i: INTEGER;
  BEGIN
    WHILE (position < sourceLength) & (source[position] <= " ") DO INC(position) END;
    tokenStart := position; tokenText := "";
    IF position >= sourceLength THEN
      tokenKind := endToken
    ELSE
      ch := source[position];
      IF (ch = "(") & (position + 1 < sourceLength) & (source[position + 1] = "*") THEN
        tokenKind := commentToken; INC(position, 2);
        WHILE (position + 1 < sourceLength)
            & ~((source[position] = "*") & (source[position + 1] = ")")) DO
          INC(position)
        END;
        IF position + 1 >= sourceLength THEN Fail("a comment does not end") END;
        INC(position, 2)
      ELSIF IsLetter(ch) THEN
        tokenKind := nameToken; i := 0;
        WHILE (position < sourceLength)
            & (IsLetter(source[position]) OR IsDigit(source[position])) DO
          IF i = LEN(tokenText) - 1 THEN Fail("a name is too long") END;
          tokenText[i] := source[position]; INC(i); INC(position)
        END;
        tokenText[i] := 0X
      ELSIF (ch = '"') OR (ch = "'") THEN
        tokenKind := stringToken; quote := ch; INC(position); i := 0;
        WHILE (position < sourceLength) & (source[position] # quote)
            & (source[position] # 0AX) DO
          IF i = LEN(tokenText) - 1 THEN Fail("a string is too long") END;
          tokenText[i] := source[position]; INC(i); INC(position)
        END;
        IF (position >= sourceLength) OR (source[position] # quote) THEN
          Fail("a string does not end on its line")
        END;
        IF i = 0 THEN Fail("a string is empty") END;
        tokenText[i] := 0X; INC(position)
      ELSIF ((ch = "<") OR (ch = ">")) & (position + 1 < sourceLength)
          & (source[position + 1] = ch) THEN
        tokenKind := symbolToken;
        tokenText[0] := ch; tokenText[1] := ch; tokenText[2] := 0X;
        INC(position, 2)
      ELSE
        tokenKind := symbolToken;
        tokenText[0] := ch; tokenText[1] := 0X;
        INC(position)
      END
    END
  END NextToken;

  PROCEDURE IsSymbol(symbol: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN (tokenKind = symbolToken) & (tokenText = symbol)
  END IsSymbol;

  PROCEDURE Expect(symbol: ARRAY OF CHAR);
    VAR message: Name;
  BEGIN
    IF ~IsSymbol(symbol) THEN
      message := "expected "; Append(message, symbol); Fail(message)
    END;
    NextToken
  END Expect;

  (* TRUE when the token is "<<" and the next is "|": alternatives added
     to a choice *)
  PROCEDURE AtAddedAlternatives(): BOOLEAN;
    VAR i: LONGINT;
  BEGIN
    IF ~IsSymbol("<<") THEN RETURN FALSE END;
    i := position;
    WHILE (i < sourceLength) & (source[i] <= " ") DO INC(i) END;
    RETURN (i < sourceLength) & (source[i] = "|")
  END AtAddedAlternatives;

  (* ---- Parser: the grammar's EBNF to nodes ---- *)

  PROCEDURE NewNode(kind: INTEGER): Node;
    VAR node: Node;
  BEGIN
    NEW(node); node.kind := kind; node.isExtension := FALSE;
    node.text := ""; node.first := NIL; node.next := NIL;
    RETURN node
  END NewNode;

  PROCEDURE AddNode(VAR first, last: Node; node: Node);
  BEGIN
    node.next := NIL;
    IF first = NIL THEN first := node ELSE last.next := node END;
    last := node
  END AddNode;

  PROCEDURE ^ Expression(): Node;

  PROCEDURE StartsFactor(): BOOLEAN;
  BEGIN
    RETURN (tokenKind = nameToken) OR (tokenKind = stringToken)
      OR IsSymbol("(") OR IsSymbol("[") OR IsSymbol("{")
      OR IsSymbol("<<") & ~AtAddedAlternatives()
  END StartsFactor;

  PROCEDURE Factor(): Node;
    VAR node: Node;
  BEGIN
    IF tokenKind = nameToken THEN
      IF IsKeyword(tokenText) THEN node := NewNode(terminal) ELSE node := NewNode(nonterminal) END;
      node.text := tokenText; NextToken
    ELSIF tokenKind = stringToken THEN
      node := NewNode(terminal); node.text := tokenText; NextToken
    ELSIF IsSymbol("(") THEN
      NextToken; node := Expression(); Expect(")")
    ELSIF IsSymbol("[") THEN
      NextToken; node := NewNode(optional); node.first := Expression(); Expect("]")
    ELSIF IsSymbol("{") THEN
      NextToken; node := NewNode(repetition); node.first := Expression(); Expect("}")
    ELSE (* "<<" *)
      NextToken; node := Expression(); Expect(">>"); node.isExtension := TRUE
    END;
    RETURN node
  END Factor;

  (* factors one after another; a group's sequence becomes part of this
     one, unless it is marked as an extension *)
  PROCEDURE Term(): Node;
    VAR first, last, node, part, nextPart: Node;
  BEGIN
    first := NIL; last := NIL;
    WHILE StartsFactor() DO
      node := Factor();
      IF (node.kind = sequence) & ~node.isExtension THEN
        part := node.first;
        WHILE part # NIL DO nextPart := part.next; AddNode(first, last, part); part := nextPart END
      ELSE
        AddNode(first, last, node)
      END
    END;
    IF first = NIL THEN
      node := NewNode(skip)
    ELSIF first.next = NIL THEN
      node := first
    ELSE
      node := NewNode(sequence); node.first := first
    END;
    RETURN node
  END Term;

  PROCEDURE Expression(): Node;
    VAR first, last, node: Node;
  BEGIN
    first := NIL; last := NIL;
    AddNode(first, last, Term());
    LOOP
      IF IsSymbol("|") THEN
        NextToken; AddNode(first, last, Term())
      ELSIF AtAddedAlternatives() THEN
        NextToken;
        WHILE IsSymbol("|") DO
          NextToken; node := Term(); node.isExtension := TRUE; AddNode(first, last, node)
        END;
        Expect(">>")
      ELSE
        EXIT
      END
    END;
    IF first.next = NIL THEN
      node := first
    ELSE
      node := NewNode(choice); node.first := first
    END;
    RETURN node
  END Expression;

  (* the contents of the comment just scanned, without its brackets and
     the blanks around them *)
  PROCEDURE AddComment(production: Production);
    VAR from, to: LONGINT; i: INTEGER;
  BEGIN
    from := tokenStart + 2; to := position - 2;
    WHILE (from < to) & (source[from] <= " ") DO INC(from) END;
    WHILE (to > from) & (source[to - 1] <= " ") DO DEC(to) END;
    i := Length(production.comments);
    IF i + (to - from) + 2 > textSize THEN Fail("too many comments") END;
    WHILE from < to DO
      IF source[from] < " " THEN production.comments[i] := " " ELSE production.comments[i] := source[from] END;
      INC(i); INC(from)
    END;
    production.comments[i] := 0AX; production.comments[i + 1] := 0X
  END AddComment;

  PROCEDURE ParseGrammar;
    VAR production: Production;
  BEGIN
    productions := NIL; lastProduction := NIL;
    position := 0; NextToken;
    WHILE tokenKind # endToken DO
      IF tokenKind = commentToken THEN
        IF lastProduction # NIL THEN AddComment(lastProduction) END;
        NextToken
      ELSIF tokenKind = nameToken THEN
        NEW(production); production.name := tokenText; production.start := tokenStart;
        production.comments := ""; production.next := NIL;
        NextToken; Expect("=");
        production.root := Expression();
        IF ~IsSymbol(".") THEN Fail("expected | or . ") END;
        production.finish := position;
        NextToken;
        IF lastProduction = NIL THEN productions := production ELSE lastProduction.next := production END;
        lastProduction := production
      ELSE
        Fail("expected a production")
      END
    END;
    IF productions = NIL THEN Fail("no productions") END
  END ParseGrammar;

  (* ---- Text: the productions without the marks ---- *)

  (* source[from..to - 1] without "<<" and ">>" outside strings, and with
     no blanks at the end of a line *)
  PROCEDURE Unmarked(from, to: LONGINT; VAR text: Text);
    VAR i: INTEGER; quote: CHAR;
  BEGIN
    i := 0; quote := 0X;
    WHILE from < to DO
      IF (quote = 0X) & (from + 1 < to) & ((source[from] = "<") OR (source[from] = ">"))
          & (source[from + 1] = source[from]) THEN
        INC(from, 2)
      ELSE
        IF source[from] = 0AX THEN
          quote := 0X;
          WHILE (i > 0) & (text[i - 1] = " ") DO DEC(i) END
        ELSIF quote = 0X THEN
          IF (source[from] = '"') OR (source[from] = "'") THEN quote := source[from] END
        ELSIF source[from] = quote THEN
          quote := 0X
        END;
        IF i = textSize - 1 THEN Fail("a production is too long") END;
        text[i] := source[from]; INC(i); INC(from)
      END
    END;
    WHILE (i > 0) & (text[i - 1] <= " ") DO DEC(i) END;
    text[i] := 0X
  END Unmarked;

  PROCEDURE WriteEbnf;
    VAR text: Text;
  BEGIN
    Unmarked(productions.start, sourceLength, text);
    Out.String(text); Out.Ln
  END WriteEbnf;

  (* the heading's identifier as GitHub and pandoc's gfm make it *)
  PROCEDURE WriteSlug(title: ARRAY OF CHAR);
    VAR i: INTEGER; ch: CHAR;
  BEGIN
    i := 0;
    WHILE title[i] # 0X DO
      ch := title[i];
      IF (ch >= "A") & (ch <= "Z") THEN Out.Char(CHR(ORD(ch) - ORD("A") + ORD("a")))
      ELSIF (ch >= "a") & (ch <= "z") OR IsDigit(ch) OR (ch = "-") OR (ch = "_") THEN Out.Char(ch)
      ELSIF ch = " " THEN Out.Char("-")
      END;
      INC(i)
    END
  END WriteSlug;

  (* "Extension: [Title](#title)." for a comment "Extension: Title",
     with ", " between several *)
  PROCEDURE WriteExtensionLinks(comment: ARRAY OF CHAR);
    VAR i, j: INTEGER; title: Name;
  BEGIN
    i := 0;
    WHILE (comment[i] # 0X) & (comment[i] # ":") DO Out.Char(comment[i]); INC(i) END;
    IF comment[i] # ":" THEN tokenStart := lastProduction.start; Fail("a comment is not Extension: or Extensions:") END;
    Out.String(": "); INC(i);
    LOOP
      WHILE comment[i] = " " DO INC(i) END;
      j := 0;
      WHILE (comment[i] # 0X) & (comment[i] # ";") DO title[j] := comment[i]; INC(j); INC(i) END;
      WHILE (j > 0) & (title[j - 1] = " ") DO DEC(j) END;
      title[j] := 0X;
      Out.Char("["); Out.String(title); Out.String("](#"); WriteSlug(title); Out.Char(")");
      IF comment[i] = ";" THEN Out.String(", "); INC(i) ELSE EXIT END
    END;
    Out.Char(".")
  END WriteExtensionLinks;

  (* one production for Appendix B: "Name = " and the rest, each line
     after the first indented to stand under the first's right side *)
  PROCEDURE WriteProduction(production: Production);
    VAR text: Text; i, column, rightSide, indent, blanks: INTEGER;
  BEGIN
    Unmarked(production.start, production.finish, text);
    Out.String(production.name); Out.String(" = ");
    i := Length(production.name);
    WHILE text[i] # "=" DO INC(i) END;
    INC(i);
    WHILE text[i] = " " DO INC(i) END;
    rightSide := i; indent := Length(production.name) + 3;
    WHILE text[i] # 0X DO
      Out.Char(text[i]);
      IF text[i] = 0AX THEN
        INC(i); blanks := 0;
        WHILE (text[i] = " ") & (blanks < rightSide) DO INC(i); INC(blanks) END;
        FOR column := 1 TO indent DO Out.Char(" ") END
      ELSE
        INC(i)
      END
    END;
    Out.Ln
  END WriteProduction;

  PROCEDURE WriteDiagramsText;
    VAR production: Production; comment: Name; i, j: INTEGER;
  BEGIN
    production := productions;
    WHILE production # NIL DO
      Out.String("#### "); Out.String(production.name); Out.Ln; Out.Ln;
      Out.String("```text"); Out.Ln;
      WriteProduction(production);
      Out.String("```"); Out.Ln; Out.Ln;
      i := 0;
      WHILE production.comments[i] # 0X DO
        j := 0;
        WHILE production.comments[i] # 0AX DO comment[j] := production.comments[i]; INC(i); INC(j) END;
        comment[j] := 0X; INC(i);
        WriteExtensionLinks(comment); Out.Ln; Out.Ln
      END;
      Out.String("!["); Out.String(production.name); Out.String("](syntax/");
      Out.String(production.name); Out.String(".svg)"); Out.Ln; Out.Ln;
      production := production.next
    END
  END WriteDiagramsText;

  (* ---- Layout ---- *)

  (* where an alternative of a choice after the first is entered, below
     the lowest point of the one before, bottom *)
  PROCEDURE AlternativeY(bottom: INTEGER; alternative: Node; mainHeight: INTEGER): INTEGER;
    VAR y: INTEGER;
  BEGIN
    y := Max(bottom + verticalSpace + alternative.up, 2 * radius);
    RETURN Max(y, mainHeight + 2 * radius - alternative.height)
  END AlternativeY;

  (* where the row after one that leaves at exitY is entered, and the
     line that leads back to its left: turnY *)
  PROCEDURE RowTurn(row: Node; exitY: INTEGER; VAR turnY, nextY: INTEGER);
  BEGIN
    turnY := exitY + Max(2 * radius, row.down + verticalSpace);
    nextY := turnY + Max(2 * radius, row.next.up + verticalSpace)
  END RowTurn;

  PROCEDURE Measure(node: Node);
    VAR part: Node; x, y, bottom, widest, turnY: INTEGER;
  BEGIN
    CASE node.kind OF
      terminal, nonterminal:
        node.width := Length(node.text) * characterWidth + 2 * boxPadding;
        node.up := halfBoxHeight; node.down := halfBoxHeight; node.height := 0
    | skip:
        node.width := 0; node.up := 0; node.down := 0; node.height := 0
    | sequence:
        x := 0; y := 0; node.up := 0; bottom := 0; part := node.first;
        WHILE part # NIL DO
          Measure(part);
          node.up := Max(node.up, part.up - y);
          bottom := Max(bottom, y + part.height + part.down);
          INC(x, part.width); INC(y, part.height);
          IF part.next # NIL THEN INC(x, gap) END;
          part := part.next
        END;
        node.width := x; node.height := y; node.down := bottom - y
    | stack:
        widest := 0; part := node.first;
        WHILE part # NIL DO Measure(part); widest := Max(widest, part.width); part := part.next END;
        y := 0; part := node.first;
        WHILE part.next # NIL DO RowTurn(part, y + part.height, turnY, y); part := part.next END;
        node.width := widest + 2 * radius; node.up := node.first.up;
        node.height := y + part.height; node.down := part.down
    | choice:
        widest := 0; part := node.first;
        WHILE part # NIL DO Measure(part); widest := Max(widest, part.width); part := part.next END;
        part := node.first;
        node.up := part.up; node.height := part.height;
        bottom := part.height + part.down; part := part.next;
        WHILE part # NIL DO
          y := AlternativeY(bottom, part, node.height);
          bottom := y + part.height + part.down; part := part.next
        END;
        node.width := widest + 4 * radius; node.down := bottom - node.height
    | optional, repetition:
        part := node.first; Measure(part);
        node.width := part.width + 4 * radius;
        node.up := Max(2 * radius, part.up + verticalSpace);
        node.height := part.height;
        IF node.kind = optional THEN node.down := part.down
        ELSE node.down := Max(2 * radius, part.down + verticalSpace)
        END
    END
  END Measure;

  (* fits node into budget pixels where it can, breaking a sequence too
     wide into rows *)
  PROCEDURE Fit(node: Node; budget: INTEGER);
    VAR
      part, nextPart, rows, lastRow, row, rowLast: Node;
      rowWidth: INTEGER;
  BEGIN
    Measure(node);
    IF (node.kind = sequence) & (node.width > budget) THEN
      part := node.first;
      WHILE part # NIL DO Fit(part, budget - 2 * radius); part := part.next END;
      rows := NIL; lastRow := NIL; row := NIL; rowLast := NIL; rowWidth := 0;
      part := node.first;
      WHILE part # NIL DO
        nextPart := part.next;
        IF (row # NIL) & (rowWidth + gap + part.width > budget - 2 * radius) THEN
          AddNode(rows, lastRow, row); row := NIL
        END;
        IF row = NIL THEN
          row := NewNode(sequence); rowLast := NIL; rowWidth := part.width
        ELSE
          INC(rowWidth, gap + part.width)
        END;
        AddNode(row.first, rowLast, part);
        part := nextPart
      END;
      AddNode(rows, lastRow, row);
      node.kind := stack; node.first := rows;
      Measure(node)
    ELSIF node.kind = choice THEN
      part := node.first;
      WHILE part # NIL DO Fit(part, budget - 4 * radius); part := part.next END;
      Measure(node)
    ELSIF (node.kind = optional) OR (node.kind = repetition) THEN
      Fit(node.first, budget - 4 * radius); Measure(node)
    END
  END Fit;

  (* ---- SVG ---- *)

  PROCEDURE Attribute(name: ARRAY OF CHAR; value: INTEGER);
  BEGIN
    Out.Char(" "); Out.String(name); Out.String('="'); Out.Int(value, 0); Out.Char('"')
  END Attribute;

  PROCEDURE Stroke(isExtension: BOOLEAN);
  BEGIN
    IF isExtension THEN Out.String(' stroke="#b35400" stroke-dasharray="6 3"')
    ELSE Out.String(' stroke="#222222"')
    END
  END Stroke;

  PROCEDURE BeginPath(x, y: INTEGER; isExtension: BOOLEAN);
  BEGIN
    Out.String("<path"); Stroke(isExtension);
    Out.String(' d="M'); Out.Int(x, 0); Out.Char(" "); Out.Int(y, 0)
  END BeginPath;

  PROCEDURE Horizontal(x: INTEGER);
  BEGIN
    Out.String(" H"); Out.Int(x, 0)
  END Horizontal;

  PROCEDURE Vertical(y: INTEGER);
  BEGIN
    Out.String(" V"); Out.Int(y, 0)
  END Vertical;

  (* a quarter circle to dx, dy from where the path is *)
  PROCEDURE Turn(dx, dy: INTEGER; clockwise: BOOLEAN);
  BEGIN
    Out.String(" a"); Out.Int(radius, 0); Out.Char(" "); Out.Int(radius, 0);
    IF clockwise THEN Out.String(" 0 0 1 ") ELSE Out.String(" 0 0 0 ") END;
    Out.Int(dx, 0); Out.Char(" "); Out.Int(dy, 0)
  END Turn;

  PROCEDURE EndPath;
  BEGIN
    Out.String('"/>'); Out.Ln
  END EndPath;

  PROCEDURE Line(fromX, y, toX: INTEGER; isExtension: BOOLEAN);
  BEGIN
    IF toX > fromX THEN BeginPath(fromX, y, isExtension); Horizontal(toX); EndPath END
  END Line;

  (* an arrowhead pointing left, its point at x, y *)
  PROCEDURE LeftArrow(x, y: INTEGER; isExtension: BOOLEAN);
  BEGIN
    Out.String('<path stroke="none"');
    IF isExtension THEN Out.String(' fill="#b35400"') ELSE Out.String(' fill="#222222"') END;
    Out.String(' d="M'); Out.Int(x, 0); Out.Char(" "); Out.Int(y, 0);
    Out.String(' l8 -4 v8 z"/>'); Out.Ln
  END LeftArrow;

  PROCEDURE WriteEscaped(s: ARRAY OF CHAR);
    VAR i: INTEGER;
  BEGIN
    i := 0;
    WHILE s[i] # 0X DO
      IF s[i] = "&" THEN Out.String("&amp;")
      ELSIF s[i] = "<" THEN Out.String("&lt;")
      ELSIF s[i] = ">" THEN Out.String("&gt;")
      ELSE Out.Char(s[i])
      END;
      INC(i)
    END
  END WriteEscaped;

  PROCEDURE DrawBox(node: Node; x, y: INTEGER; isExtension: BOOLEAN);
  BEGIN
    Out.String("<rect"); Attribute("x", x); Attribute("y", y - halfBoxHeight);
    Attribute("width", node.width); Attribute("height", 2 * halfBoxHeight);
    IF node.kind = terminal THEN Attribute("rx", halfBoxHeight) END;
    IF isExtension THEN Out.String(' fill="#fff1e0"') ELSE Out.String(' fill="#f2f2f2"') END;
    Stroke(isExtension); Out.String("/>"); Out.Ln;
    Out.String('<text text-anchor="middle" stroke="none" fill="#000000"');
    Attribute("x", x + node.width DIV 2); Attribute("y", y + 4); Out.Char(">");
    WriteEscaped(node.text); Out.String("</text>"); Out.Ln
  END DrawBox;

  PROCEDURE ^ Draw(node: Node; x, y: INTEGER; isExtension: BOOLEAN);

  PROCEDURE DrawSequence(node: Node; x, y: INTEGER; isExtension: BOOLEAN);
    VAR part: Node;
  BEGIN
    part := node.first;
    WHILE part # NIL DO
      Draw(part, x, y, isExtension);
      INC(x, part.width); INC(y, part.height);
      IF part.next # NIL THEN Line(x, y, x + gap, isExtension); INC(x, gap) END;
      part := part.next
    END
  END DrawSequence;

  PROCEDURE DrawStack(node: Node; x, y: INTEGER; isExtension: BOOLEAN);
    VAR row: Node; exitY, turnY, nextY: INTEGER;
  BEGIN
    Line(x, y, x + radius, isExtension);
    row := node.first;
    WHILE row # NIL DO
      Draw(row, x + radius, y, isExtension);
      exitY := y + row.height;
      IF row.next = NIL THEN
        Line(x + radius + row.width, exitY, x + node.width, isExtension)
      ELSE
        RowTurn(row, exitY, turnY, nextY);
        BeginPath(x + radius + row.width, exitY, isExtension);
        Horizontal(x + node.width - radius); Turn(radius, radius, TRUE);
        Vertical(turnY - radius); Turn(-radius, radius, TRUE);
        Horizontal(x + radius); Turn(-radius, radius, FALSE);
        Vertical(nextY - radius); Turn(radius, radius, FALSE);
        EndPath;
        LeftArrow(x + node.width DIV 2 - 4, turnY, isExtension);
        y := nextY
      END;
      row := row.next
    END
  END DrawStack;

  PROCEDURE DrawChoice(node: Node; x, y: INTEGER; isExtension: BOOLEAN);
    VAR
      part: Node; count, i, bottom: INTEGER;
      alternative: ARRAY maximumAlternatives OF Node;
      alternativeY: ARRAY maximumAlternatives OF INTEGER;
      branchIsExtension: BOOLEAN;
  BEGIN
    count := 0; part := node.first;
    bottom := part.height + part.down;
    WHILE part # NIL DO
      IF count = maximumAlternatives THEN
        Err.String("syntax-diagrams: too many alternatives"); Err.Ln; HALT(1)
      END;
      alternative[count] := part;
      IF count = 0 THEN
        alternativeY[0] := y
      ELSE
        alternativeY[count] := y + AlternativeY(bottom, part, node.height);
        bottom := alternativeY[count] - y + part.height + part.down
      END;
      INC(count); part := part.next
    END;
    (* the ways down to the alternatives and back, the lowest first, so
       that a way shared by alternatives above it is drawn as theirs *)
    FOR i := count - 1 TO 1 BY -1 DO
      part := alternative[i]; branchIsExtension := isExtension OR part.isExtension;
      BeginPath(x, y, branchIsExtension); Turn(radius, radius, TRUE);
      Vertical(alternativeY[i] - radius); Turn(radius, radius, FALSE);
      EndPath;
      BeginPath(x + 2 * radius + part.width, alternativeY[i] + part.height, branchIsExtension);
      Horizontal(x + node.width - 2 * radius); Turn(radius, -radius, FALSE);
      Vertical(y + node.height + radius); Turn(radius, -radius, TRUE);
      EndPath
    END;
    part := alternative[0]; branchIsExtension := isExtension OR part.isExtension;
    Line(x, y, x + 2 * radius, branchIsExtension);
    Line(x + 2 * radius + part.width, y + part.height, x + node.width, branchIsExtension);
    FOR i := 0 TO count - 1 DO
      Draw(alternative[i], x + 2 * radius, alternativeY[i], isExtension)
    END
  END DrawChoice;

  PROCEDURE DrawLoop(node: Node; x, y: INTEGER; isExtension: BOOLEAN);
    VAR item: Node; top, bottom, exitY: INTEGER;
  BEGIN
    item := node.first;
    top := y - node.up; exitY := y + node.height;
    (* the way around, above *)
    BeginPath(x, y, isExtension); Turn(radius, -radius, FALSE);
    Vertical(top + radius); Turn(radius, -radius, TRUE);
    Horizontal(x + node.width - 2 * radius); Turn(radius, radius, TRUE);
    Vertical(exitY - radius); Turn(radius, radius, FALSE);
    EndPath;
    Line(x, y, x + 2 * radius, isExtension);
    Line(x + 2 * radius + item.width, exitY, x + node.width, isExtension);
    IF node.kind = repetition THEN
      (* the way back, below *)
      bottom := exitY + node.down;
      BeginPath(x + node.width - 2 * radius, exitY, isExtension);
      Turn(radius, radius, TRUE); Vertical(bottom - radius);
      Turn(-radius, radius, TRUE); Horizontal(x + 2 * radius);
      Turn(-radius, -radius, TRUE); Vertical(y + radius);
      Turn(radius, -radius, TRUE);
      EndPath;
      LeftArrow(x + node.width DIV 2 - 4, bottom, isExtension)
    END;
    Draw(item, x + 2 * radius, y, isExtension)
  END DrawLoop;

  PROCEDURE Draw(node: Node; x, y: INTEGER; isExtension: BOOLEAN);
  BEGIN
    isExtension := isExtension OR node.isExtension;
    CASE node.kind OF
      terminal, nonterminal: DrawBox(node, x, y, isExtension)
    | skip:
    | sequence: DrawSequence(node, x, y, isExtension)
    | stack: DrawStack(node, x, y, isExtension)
    | choice: DrawChoice(node, x, y, isExtension)
    | optional, repetition: DrawLoop(node, x, y, isExtension)
    END
  END Draw;

  PROCEDURE WriteSvg(production: Production);
    VAR root: Node; width, height, x, y, endX, endY: INTEGER;
  BEGIN
    root := production.root;
    Fit(root, maximumWidth);
    width := root.width + 2 * (margin + markerLength);
    height := root.up + root.height + root.down + 2 * margin;
    x := margin; y := margin + root.up;
    Out.String('<svg xmlns="http://www.w3.org/2000/svg"');
    Attribute("width", width); Attribute("height", height);
    Out.String(' viewBox="0 0 '); Out.Int(width, 0); Out.Char(" "); Out.Int(height, 0);
    Out.String('" font-family="DejaVu Sans Mono, Menlo, Consolas, monospace" font-size="13">');
    Out.Ln;
    Out.String("<title>"); Out.String(production.name); Out.String("</title>"); Out.Ln;
    Out.String('<rect width="100%" height="100%" fill="#ffffff"/>'); Out.Ln;
    Out.String('<g fill="none" stroke-width="1.5">'); Out.Ln;
    BeginPath(x, y - 8, FALSE); Vertical(y + 8); EndPath;
    Line(x, y, x + markerLength, FALSE);
    Draw(root, x + markerLength, y, FALSE);
    endX := x + markerLength + root.width; endY := y + root.height;
    Line(endX, endY, endX + markerLength, FALSE);
    BeginPath(endX + markerLength, endY - 8, FALSE); Vertical(endY + 8); EndPath;
    Out.String("</g>"); Out.Ln;
    Out.String("</svg>"); Out.Ln
  END WriteSvg;

  PROCEDURE Run;
    VAR production: Production;
  BEGIN
    ReadSource;
    ParseGrammar;
    Out.String("=== ebnf"); Out.Ln; WriteEbnf;
    Out.String("=== diagrams"); Out.Ln; WriteDiagramsText;
    production := productions;
    WHILE production # NIL DO
      Out.String("=== svg "); Out.String(production.name); Out.Ln;
      WriteSvg(production);
      production := production.next
    END;
    Out.String("=== end"); Out.Ln
  END Run;

BEGIN
  Run
END SyntaxDiagrams.
