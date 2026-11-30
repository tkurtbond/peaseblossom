MODULE heapfull;
  (* PLAN.md Phase 9 step 5: a NEW the heap cannot satisfy traps 11
     (since "Ongoing implementation enhancements", 15; until then, as in
     voc, it left NIL, and the NIL check on its first use stopped the
     program). Prints "A", keeps allocating with every block still
     reachable (so no collection can help) until the ceiling stops it;
     must trap before "B". *)
  IMPORT GarbageCollectedHeap, Out;
  TYPE
    Node = POINTER TO NodeDesc;
    NodeDesc = RECORD
      next: Node;
      value: INTEGER
    END;
  VAR
    keep, n: Node;
BEGIN
  GarbageCollectedHeap.SetHeapLimit(300000);
  Out.String("A");
  LOOP
    NEW(n); n.next := keep; keep := n
  END;
  Out.String("B")
END heapfull.
