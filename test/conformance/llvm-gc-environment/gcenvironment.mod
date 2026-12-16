MODULE gcenvironment;
  (* The collector's settings from the environment (PLAN.md, "Ongoing
     implementation enhancements", 29): GarbageCollectedHeap's body reads
     POC_HEAP_LIMIT, POC_HEAP_CHUNK, POC_HEAP_GROWTH, POC_HEAP_FUTILE and
     POC_HEAP_MARK_STACK, and a setting so given wins over the program's
     setter call. test.sh runs each case with the names it sets.

     case 0 f: SetChunkSize(2048), SetGrowthFactor(400), a growing list
               with churn; whether the heap is f..f + f DIV 4 per cent of
               the live data at the last collection (gcgrowth's test).
     case 1:   SetHeapLimit(1 GiB), then keeps about 4 MB of records.
     case 2:   SetChunkSize(1 MiB), then one record; whether the heap is
               under 8 KB.
     case 3:   SetMarkStackCapacity(16384), SetFutileCollectionLimit(2,
               5), then a list of 20000 records, collected and counted. *)
  IMPORT Modules, Out, GarbageCollectedHeap;
  CONST
    kept = 20000;
    churn = 3; (* garbage records made for each one kept *)
  TYPE
    Node = POINTER TO NodeDesc;
    NodeDesc = RECORD next: Node; payload: ARRAY 48 OF CHAR END;
    Big = POINTER TO BigDesc;
    BigDesc = RECORD next: Big; payload: ARRAY 4000 OF CHAR END;
  VAR
    which, factor, count: LONGINT;
    list, n: Node;
    bigList, b: Big;

  PROCEDURE Grow;
    VAR n, garbage: Node; i, j: LONGINT;
  BEGIN
    FOR i := 1 TO kept DO
      NEW(n); n.next := list; list := n;
      FOR j := 1 TO churn DO NEW(garbage); garbage.next := NIL END
    END
  END Grow;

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
  CASE which OF
    0:
      Modules.GetIntArg(2, factor);
      GarbageCollectedHeap.SetChunkSize(2048);
      GarbageCollectedHeap.SetGrowthFactor(400);
      Grow;
      Report(factor, factor + factor DIV 4)
  | 1:
      GarbageCollectedHeap.SetHeapLimit(1073741824);
      FOR count := 1 TO 1000 DO NEW(b); b.next := bigList; bigList := b END;
      Out.String("kept 1000 records of 4 KB"); Out.Ln
  | 2:
      GarbageCollectedHeap.SetChunkSize(1048576);
      NEW(n);
      IF GarbageCollectedHeap.HeapBytes() < 8192 THEN
        Out.String("heap under 8 KB")
      ELSE
        Out.String("heap 8 KB or more")
      END;
      Out.Ln
  | 3:
      GarbageCollectedHeap.SetMarkStackCapacity(16384);
      GarbageCollectedHeap.SetFutileCollectionLimit(2, 5);
      Grow;
      GarbageCollectedHeap.Collect;
      count := 0;
      n := list;
      WHILE n # NIL DO INC(count); n := n.next END;
      Out.String("list of "); Out.Int(count, 0); Out.Ln
  END
END gcenvironment.
