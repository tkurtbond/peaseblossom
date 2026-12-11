MODULE direct;
  (* Bug 49: a record that holds an extension of itself, with no pointer
     between, contains itself (contrast semantic-reject-direct-value-cycle,
     where it names itself). poc accepted it, and a constant of it
     overflowed the stack filling in the field defaults. Each is now
     refused where the record is named as the base. *)
  TYPE
    Field = RECORD x: INTEGER; p: RECORD (Field) z: INTEGER := 7 END END;
    Element = RECORD x: INTEGER; a: ARRAY 2 OF RECORD (Element) END END;
    Nested = RECORD x: INTEGER; q: RECORD y: INTEGER; p: RECORD (Nested) END END END;
    Parameter = RECORD x: INTEGER; f: PROCEDURE (VAR p: RECORD (Parameter) END) END;
  CONST
    origin = Field{x := 0};
END direct.
