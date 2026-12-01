MODULE gcfutile;
  (* A heap at its ceiling (PLAN.md, "Ongoing implementation enhancements",
     16). The program keeps a growing list and makes churn garbage records
     for each record it keeps, under a 2 MB ceiling of 2 KB chunks, until
     a NEW finds no room; then its hook says how the heap got there and
     answers FALSE, and the NEW traps 11.

     Once the heap holds more than half its ceiling, it must reach the
     ceiling, HeapBytes() within four chunks of the limit, in a few
     collections (part 0: it grows by as much as the ceiling leaves, where
     until 2026-12-01 it grew by a default chunk per collection: 6
     collections here on x86-64, where the old growth took 94). Then
     the room each collection finds shrinks, and the records made between
     the last two collections before the hook say how much there was:

     case 0: the rule on (the default, 2% free and 5 in a row): Allocate
             gives up while each collection still finds room for many
             records - "room left".
     case 1: SetFutileCollectionLimit(0, 5), the rule off: the hook is
             reached only when a collection finds room for next to
             nothing - "no room left".
     case 2: the rule turned off, then settings out of range, which
             leave it off - as case 1.

     The case is the program's argument; test.sh runs each under both size
     models. *)
  IMPORT SYSTEM, Modules, Out, GarbageCollectedHeap;
  CONST
    limit = 2097152; chunk = 2048;
    churn = 7; (* garbage records made for each one kept *)
  TYPE
    Node = POINTER TO NodeDesc;
    NodeDesc = RECORD next: Node; payload: ARRAY 48 OF CHAR END;
  VAR
    which: LONGINT;
    list: Node;
    (* the collections when the heap first held more than half its
       ceiling, and when it first came within four chunks of it; -1
       before *)
    atHalf, atCeiling: LONGINT;
    (* the records made since the last collection, and between the two
       before it *)
    interval, lastInterval: LONGINT;
    seen: LONGINT; (* CollectionCount() when last looked at *)

  (* after each NEW: notes a collection and the ceiling *)
  PROCEDURE Tick;
    VAR count: LONGINT;
  BEGIN
    INC(interval);
    count := GarbageCollectedHeap.CollectionCount();
    IF count # seen THEN
      seen := count; lastInterval := interval; interval := 0
    END;
    IF (atHalf < 0) & (GarbageCollectedHeap.HeapBytes() > limit DIV 2) THEN
      atHalf := count
    END;
    IF (atCeiling < 0) & (GarbageCollectedHeap.HeapBytes() > limit - 4 * chunk) THEN
      atCeiling := count
    END
  END Tick;

  PROCEDURE Report(size: SYSTEM.ADDRESS): BOOLEAN;
  BEGIN
    Out.String("hook: ");
    IF atCeiling < 0 THEN
      Out.String("the ceiling never reached")
    ELSIF atCeiling - atHalf <= 12 THEN
      Out.String("the ceiling reached in a few collections from half of it")
    ELSE
      Out.String("the ceiling reached only ");
      Out.Int(atCeiling - atHalf, 0); Out.String(" collections after half of it")
    END;
    Out.String(", ");
    IF GarbageCollectedHeap.HeapBytes() > limit THEN Out.String("past the ceiling, ") END;
    IF lastInterval >= 50 THEN Out.String("room left") ELSE Out.String("no room left") END;
    Out.Ln;
    RETURN FALSE
  END Report;

  PROCEDURE Grow;
    VAR n, garbage: Node; i: LONGINT;
  BEGIN
    LOOP
      NEW(n); n.next := list; list := n; Tick;
      FOR i := 1 TO churn DO NEW(garbage); garbage.next := NIL; Tick END
    END
  END Grow;

BEGIN
  Modules.GetIntArg(1, which);
  GarbageCollectedHeap.SetChunkSize(chunk);
  GarbageCollectedHeap.SetHeapLimit(limit);
  GarbageCollectedHeap.AddOutOfMemoryHook(Report);
  atHalf := -1; atCeiling := -1;
  CASE which OF
    0:
  | 1: GarbageCollectedHeap.SetFutileCollectionLimit(0, 5)
  | 2: GarbageCollectedHeap.SetFutileCollectionLimit(0, 5);
       GarbageCollectedHeap.SetFutileCollectionLimit(100, 5);
       GarbageCollectedHeap.SetFutileCollectionLimit(-1, 5);
       GarbageCollectedHeap.SetFutileCollectionLimit(2, 0)
  END;
  Grow
END gcfutile.
