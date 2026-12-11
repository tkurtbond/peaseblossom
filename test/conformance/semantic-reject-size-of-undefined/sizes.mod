MODULE sizes;
  (* Bug 48: SIZE of a type that holds a field or an element whose type
     is undeclared stopped poc with a division by zero (an alignment of
     0). Each undeclared name is reported once; the SIZEs are not, nor is
     an array whose length is one of them. *)
  TYPE
    R = RECORD next: PEND; n: INTEGER END;
    A = ARRAY 3 OF PEND;
    S = RECORD n: INTEGER; a: ARRAY 2 OF Missing END;
    E = RECORD (R) m: INTEGER END;
    Fine = RECORD n: INTEGER; p: POINTER TO R END;
  CONST
    r = SIZE(R);
    a = SIZE(A);
    s = SIZE(S);
    e = SIZE(E);
    fine = SIZE(Fine);
  VAR buffer: ARRAY r OF CHAR;
END sizes.
