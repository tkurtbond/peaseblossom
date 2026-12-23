MODULE gcmarkstack;
  (* PLAN.md "Ongoing implementation enhancements" 32: marking an array of
     100000 pointers queues more blocks than the mark stack's 16384
     entries. By default the stack grows; with a size given by
     POC_HEAP_MARK_STACK it does not, and the marked blocks are traced
     again. Either way every node, and the one each leads to, survives,
     and the live data found is the same (test.sh compares the runs). *)
  IMPORT GarbageCollectedHeap, Out;
  CONST
    nodes = 100000;
  TYPE
    Node = POINTER TO RECORD
      next: Node;
      value: LONGINT
    END;
  VAR
    all: POINTER TO ARRAY OF Node;
    round, bad: INTEGER;
    k: LONGINT;

  PROCEDURE Fill;
    VAR k: LONGINT;
  BEGIN
    NEW(all, nodes);
    FOR k := 0 TO nodes - 1 DO
      NEW(all[k]); all[k].value := k;
      NEW(all[k].next); all[k].next.value := -k
    END
  END Fill;

  PROCEDURE Churn;
    VAR k: LONGINT; garbage: Node;
  BEGIN
    FOR k := 1 TO nodes DO NEW(garbage); garbage.value := 7 END
  END Churn;

BEGIN
  Fill;
  bad := 0;
  FOR round := 1 TO 3 DO
    GarbageCollectedHeap.Collect;
    Churn;
    FOR k := 0 TO nodes - 1 DO
      IF (all[k].value # k) OR (all[k].next.value # -k) THEN bad := 1 END
    END
  END;
  IF bad = 0 THEN Out.String("every node survives") ELSE Out.String("FAIL: a node was freed") END;
  Out.Ln
END gcmarkstack.
