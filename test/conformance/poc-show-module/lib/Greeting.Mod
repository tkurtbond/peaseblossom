MODULE Greeting; (* the library's: -show-module finds it before src's *)
  CONST greeting* = "hello, library";
  TYPE Count* = RECORD n*: INTEGER; hidden: INTEGER END;
  PROCEDURE Greet*(VAR c: Count); BEGIN INC(c.n) END Greet;
  PROCEDURE Hidden; END Hidden;
END Greeting.
