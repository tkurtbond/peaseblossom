MODULE NestedOut;
  (* prints what VaxNestedAndOr gives (its comment says why), on both
     backends: EndsName for each text, then Mixed's two flags and how many
     calls it made for each case *)
  IMPORT Out, VaxNestedAndOr;
  VAR b: VaxNestedAndOr.Buffer;

  PROCEDURE Flag(f: BOOLEAN);
  BEGIN
    IF f THEN Out.String("T") ELSE Out.String("F") END
  END Flag;

  PROCEDURE Ends(text: ARRAY OF CHAR; j, length: INTEGER);
  BEGIN
    COPY(text, b^);
    Out.String(text); Out.Char(" ");
    Flag(VaxNestedAndOr.EndsName(b, 0, j, length)); Out.Ln
  END Ends;

  PROCEDURE Mixed(a, c, d: BOOLEAN; k: INTEGER);
    VAR x, y: BOOLEAN;
  BEGIN
    VaxNestedAndOr.calls := 0;
    VaxNestedAndOr.Mixed(a, c, d, k, x, y);
    Flag(x); Out.Char(" "); Flag(y); Out.Char(" ");
    Out.Int(VaxNestedAndOr.calls, 0); Out.Ln
  END Mixed;

BEGIN
  NEW(b, 16);
  Ends("MODULE x;", 0, 16); Ends("MODULEx;", 0, 16); Ends("MODULE9;", 0, 16);
  Ends("MODULE_;", 0, 16); Ends("MODULE$;", 0, 16); Ends("MODULE(*", 0, 16);
  Ends("MODULE", 0, 6); Ends("MODULE x;", 1, 16);
  Mixed(TRUE, TRUE, TRUE, 5); Mixed(TRUE, FALSE, TRUE, 5); Mixed(TRUE, FALSE, TRUE, -5);
  Mixed(TRUE, FALSE, FALSE, 5); Mixed(FALSE, TRUE, FALSE, 5); Mixed(TRUE, FALSE, TRUE, 0);
  Mixed(FALSE, FALSE, FALSE, 5)
END NestedOut.
