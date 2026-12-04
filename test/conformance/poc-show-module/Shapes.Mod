MODULE Shapes;
  TYPE
    Shape* = POINTER TO ShapeDesc;
    ShapeDesc* = RECORD x*, y: INTEGER END;
  VAR count-: INTEGER;
  PROCEDURE^ Draw*(s: Shape);
  PROCEDURE (s: Shape) Move*(dx: INTEGER); BEGIN s.x := s.x + dx; Draw(s) END Move;
  PROCEDURE Draw*(s: Shape); BEGIN INC(count) END Draw;
  PROCEDURE Hidden; END Hidden;
END Shapes.
