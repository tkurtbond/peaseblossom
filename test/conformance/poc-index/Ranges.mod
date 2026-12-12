MODULE Ranges;
  (* the range of the module, from its MODULE to its END, and of each
     declaration whose type is a record written there, to its END *)
  TYPE
    Table = ARRAY 4 OF RECORD
      key: RECORD
        hash: INTEGER
      END
    END;
    Name = ARRAY 8 OF CHAR;
  VAR first, last: POINTER TO RECORD name: Name END;

  PROCEDURE Local;
    TYPE Pair = RECORD
      a, b: CHAR END;
    VAR pair: Pair;
  BEGIN pair.a := "x"
  END Local;

END Ranges.
