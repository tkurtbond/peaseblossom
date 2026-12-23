MODULE CopyLib;
  (* Large value parameters and arrays another module declares. *)
  IMPORT Out;

  TYPE
    Line* = ARRAY 4096 OF CHAR;
    Base* = RECORD n*: INTEGER; text*: ARRAY 100 OF CHAR END;
    Extended* = RECORD (Base) more*: ARRAY 50 OF LONGINT END;
    Table* = ARRAY 3 OF Base;
    Show* = PROCEDURE (line: Line; n: INTEGER);

  CONST
    greeting* = "a named string";
    origin* = Base{n := 7, text := "constant"};

  VAR line*: Line;

  (* line is the procedure's own copy: changing it changes nothing else *)
  PROCEDURE ShowLine*(line: Line; n: INTEGER);
  BEGIN
    Out.Int(n, 0); Out.String(": "); Out.String(line); Out.Ln;
    line[0] := "#"; line[4095] := "#"
  END ShowLine;

  PROCEDURE ShowBase*(b: Base);
  BEGIN
    Out.Int(b.n, 0); Out.Char(" "); Out.String(b.text); Out.Ln;
    b.n := -1; b.text := "changed"
  END ShowBase;

  PROCEDURE (VAR b: Base) Take*(from: Base);
  BEGIN
    from.n := from.n + 1; b.n := from.n; b.text := from.text
  END Take;

END CopyLib.
