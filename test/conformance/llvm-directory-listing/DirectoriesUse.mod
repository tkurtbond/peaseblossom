MODULE DirectoriesUse;
  (* Library item 9 step 4 (doc/research/file-name-operations-survey.md,
     5.7): Directories' listing of the tree test.sh (Unix) or guest-run.com
     (VMS) makes in the current directory - tree holding alpha.mod (two
     versions on VMS), Beta.txt, a directory sub with a file in it, an
     empty directory empty, and on Unix link, a symbolic link to
     alpha.mod - and of names that are not directories. On Unix the
     entries are sorted before they are printed, as the system gives them
     in no set order; on VMS they are printed in LIB$FIND_FILE's order. *)
  IMPORT Directories, FileNames, Out;

  CONST maxNames = 32;

  TYPE Name = ARRAY 64 OF CHAR;

  VAR
    listing: Directories.Listing;
    names: ARRAY maxNames OF Name;
    kinds: ARRAY maxNames OF INTEGER;
    count: INTEGER;
    vms: BOOLEAN;

  PROCEDURE Bool(text: ARRAY OF CHAR; b: BOOLEAN);
  BEGIN
    Out.String(text); IF b THEN Out.String(" TRUE") ELSE Out.String(" FALSE") END; Out.Ln
  END Bool;

  PROCEDURE Kind(kind: INTEGER);
  BEGIN
    IF kind = Directories.regular THEN Out.String("regular")
    ELSIF kind = Directories.directory THEN Out.String("directory")
    ELSIF kind = Directories.link THEN Out.String("link")
    ELSIF kind = Directories.other THEN Out.String("other")
    ELSE Out.String("kind "); Out.Int(kind, 0)
    END
  END Kind;

  (* the listing's entries in names and kinds, sorted on Unix, name a
     buffer of 8 characters when small, else 64; whether NextEntry left
     the name empty at the end *)
  PROCEDURE Collect(small: BOOLEAN): BOOLEAN;
    VAR name: Name; short: ARRAY 8 OF CHAR; kind, k: INTEGER; more: BOOLEAN;
  BEGIN
    count := 0;
    LOOP
      IF small THEN
        more := Directories.NextEntry(listing, short, kind); COPY(short, name)
      ELSE
        more := Directories.NextEntry(listing, name, kind)
      END;
      IF ~more THEN EXIT END;
      IF count < maxNames THEN
        k := count;
        IF ~vms THEN
          WHILE (k > 0) & (name < names[k - 1]) DO
            names[k] := names[k - 1]; kinds[k] := kinds[k - 1]; DEC(k)
          END
        END;
        names[k] := name; kinds[k] := kind; INC(count)
      END
    END;
    IF small THEN RETURN short = "" ELSE RETURN name = "" END
  END Collect;

  (* dir listed, under title: its entries and their kinds *)
  PROCEDURE List(title, dir: ARRAY OF CHAR; allVersions, small: BOOLEAN);
    VAR opened, emptied: BOOLEAN; name: Name; kind, k: INTEGER;
  BEGIN
    IF allVersions THEN opened := Directories.OpenListingAllVersions(listing, dir)
    ELSE opened := Directories.OpenListing(listing, dir)
    END;
    Out.String(title); Out.String(" ["); Out.String(dir); Out.String("]:");
    IF ~opened THEN Out.String(" not opened"); Out.Ln; RETURN END;
    Out.Ln;
    emptied := Collect(small);
    FOR k := 0 TO count - 1 DO
      Out.String("  "); Out.String(names[k]); Out.String(" "); Kind(kinds[k]); Out.Ln
    END;
    Out.String("  "); Out.Int(count, 0); Out.String(" entries"); Out.Ln;
    Bool("  after the end, name empty", emptied);
    Bool("  failed", Directories.ListingFailed(listing));
    Bool("  another entry", Directories.NextEntry(listing, name, kind));
    Directories.CloseListing(listing);
    Directories.CloseListing(listing);
    Bool("  after closing, an entry", Directories.NextEntry(listing, name, kind))
  END List;

  (* whether the listing of dir has the entry wanted, of kind directory *)
  PROCEDURE Has(dir, wanted: ARRAY OF CHAR);
    VAR name: Name; kind: INTEGER; found: BOOLEAN;
  BEGIN
    found := FALSE;
    Out.String("["); Out.String(dir); Out.String("] has "); Out.String(wanted);
    IF Directories.OpenListing(listing, dir) THEN
      WHILE Directories.NextEntry(listing, name, kind) DO
        IF (name = wanted) & (kind = Directories.directory) THEN found := TRUE END
      END;
      Directories.CloseListing(listing)
    ELSE
      Out.String(" (not opened)")
    END;
    Bool(":", found)
  END Has;

  (* a listing opened again while it is open, after one entry *)
  PROCEDURE Reopen(dir, other: ARRAY OF CHAR);
    VAR name: Name; kind: INTEGER;
  BEGIN
    Bool("open again: first", Directories.OpenListing(listing, dir));
    Bool("  an entry", Directories.NextEntry(listing, name, kind));
    Bool("  second", Directories.OpenListing(listing, other));
    Bool("  an entry of the second", Directories.NextEntry(listing, name, kind));
    Directories.CloseListing(listing)
  END Reopen;

BEGIN
  vms := Directories.syntax = FileNames.vms;
  IF vms THEN
    List("tree", "[.TREE]", FALSE, FALSE);
    List("tree, every version", "[.TREE]", TRUE, FALSE);
    List("its file", "TREE.DIR", FALSE, FALSE);
    List("its file, version 1", "TREE.DIR;1", FALSE, FALSE);
    List("names of 7 characters at most", "[.TREE]", FALSE, TRUE);
    List("empty", "[.TREE.EMPTY]", FALSE, FALSE);
    List("missing", "[.NOSUCHDIRECTORY]", FALSE, FALSE);
    List("a file", "[.TREE]ALPHA.MOD", FALSE, FALSE);
    List("a file of type DIR, version 2", "TREE.DIR;2", FALSE, FALSE);
    List("a bare logical name", "SYS$LOGIN", FALSE, FALSE);
    List("a bare name", "TREE", FALSE, FALSE);
    Has("SYS$LOGIN:", "TREE.DIR");
    Has("", "TREE.DIR");
    Reopen("[.TREE]", "[.TREE.EMPTY]")
  ELSE
    List("tree", "tree", FALSE, FALSE);
    List("tree/", "tree/", FALSE, FALSE);
    List("tree, every version", "tree", TRUE, FALSE);
    List("names of 7 characters at most", "tree", FALSE, TRUE);
    List("empty", "tree/empty", FALSE, FALSE);
    List("missing", "no-such-directory", FALSE, FALSE);
    List("a file", "tree/alpha.mod", FALSE, FALSE);
    Has("", "tree");
    Has(".", "tree");
    Reopen("tree", "tree/empty")
  END
END DirectoriesUse.
