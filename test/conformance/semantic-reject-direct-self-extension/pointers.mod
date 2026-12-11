MODULE pointers;
  (* Bug 49: an extension of a record still being resolved, reached
     through a pointer, is finite and stays accepted. *)
  TYPE
    Anonymous = RECORD x: INTEGER; p: POINTER TO RECORD (Anonymous) z: INTEGER END END;
    Inner = RECORD x: INTEGER; p: POINTER TO RECORD y: INTEGER; e: RECORD (Inner) END END END;
    Forward = RECORD x: INTEGER; p: POINTER TO Extension END;
    Extension = RECORD (Forward) z: INTEGER := 7 END;
    Holder = RECORD x: INTEGER; p: POINTER TO Holds END;
    Holds = RECORD y: INTEGER; q: RECORD (Holder) END END;
  CONST
    origin = Forward{x := 0};
END pointers.
