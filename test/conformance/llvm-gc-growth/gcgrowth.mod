MODULE gcgrowth;
  (* The collector's growth factor (PLAN.md, "Ongoing implementation
     enhancements", 28). The program keeps a growing list and makes churn
     garbage records for each record it keeps, in 2 KB chunks, until the
     list holds 20000 records; then it says how big the heap is against
     the live data at the last collection: after each collection the heap
     grows until the block area is the growth factor times the live
     data, so the ratio is the factor, a little above it for the chunks'
     headers and rounding. (A collection the program made now would find
     more live data than the last one did, and a smaller ratio.)

     case 0: the default, 200 per cent.
     case 1: SetGrowthFactor(150).
     case 2: SetGrowthFactor(150), then values out of range (124, 1001,
             0, -200), which leave it at 150 - as case 1.
     case 3: SetGrowthFactor(400).

     The case is the program's argument; test.sh runs each under both size
     models. *)
  IMPORT SYSTEM, Modules, Out, GarbageCollectedHeap;
  CONST
    chunk = 2048;
    kept = 20000;
    churn = 3; (* garbage records made for each one kept *)
  TYPE
    Node = POINTER TO NodeDesc;
    NodeDesc = RECORD next: Node; payload: ARRAY 48 OF CHAR END;
  VAR
    which, factor: LONGINT;
    list: Node;

  PROCEDURE Grow;
    VAR n, garbage: Node; i, j: LONGINT;
  BEGIN
    FOR i := 1 TO kept DO
      NEW(n); n.next := list; list := n;
      FOR j := 1 TO churn DO NEW(garbage); garbage.next := NIL END
    END
  END Grow;

  (* whether the heap is between low and high per cent of the live data
     at the last collection *)
  PROCEDURE Report(low, high: LONGINT);
    VAR ratio: LONGINT;
  BEGIN
    ratio := VAL(LONGINT, GarbageCollectedHeap.HeapBytes() * 100
                   DIV GarbageCollectedHeap.LiveBytes());
    IF (ratio >= low) & (ratio <= high) THEN
      Out.String("heap within "); Out.Int(low, 0); Out.String("..");
      Out.Int(high, 0); Out.String(" per cent of the live data")
    ELSE
      Out.String("heap "); Out.Int(ratio, 0);
      Out.String(" per cent of the live data, not within ");
      Out.Int(low, 0); Out.String(".."); Out.Int(high, 0)
    END;
    Out.Ln
  END Report;

BEGIN
  Modules.GetIntArg(1, which);
  GarbageCollectedHeap.SetChunkSize(chunk);
  factor := 200;
  CASE which OF
    0:
  | 1: GarbageCollectedHeap.SetGrowthFactor(150); factor := 150
  | 2: GarbageCollectedHeap.SetGrowthFactor(150);
       GarbageCollectedHeap.SetGrowthFactor(124);
       GarbageCollectedHeap.SetGrowthFactor(1001);
       GarbageCollectedHeap.SetGrowthFactor(0);
       GarbageCollectedHeap.SetGrowthFactor(-200);
       factor := 150
  | 3: GarbageCollectedHeap.SetGrowthFactor(400); factor := 400
  END;
  Grow;
  Report(factor, factor + factor DIV 4)
END gcgrowth.
