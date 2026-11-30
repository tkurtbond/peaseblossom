MODULE heaphook;
  (* PLAN.md Phase 9 step 5 and "Ongoing implementation enhancements",
     15: the other half of heapfull - a program that registers an
     out-of-memory hook recovers when the heap's ceiling is reached, where
     NEW until then answered NIL (voc's behaviour). Prints "A", allocates
     until the hook is called, which prints "N" if the chain built so far
     is intact, drops it and answers TRUE, so that the NEW succeeds; then
     "B" at the end. *)
  IMPORT SYSTEM, GarbageCollectedHeap, Out;
  TYPE
    Node = POINTER TO NodeDesc;
    NodeDesc = RECORD
      next: Node;
      value: INTEGER
    END;
  VAR
    keep, n: Node;
    count: LONGINT;
    full: BOOLEAN;

  PROCEDURE Drop(size: SYSTEM.ADDRESS): BOOLEAN;
    VAR m: Node; left: LONGINT;
  BEGIN
    left := count; m := keep;
    WHILE m # NIL DO DEC(left); m := m.next END;
    IF left = 0 THEN Out.String("N") END;
    (* unlinked node by node: the stack is scanned conservatively, and a
       stale word that still holds a node (on i386 one does) then keeps
       that node, not the rest of the chain *)
    WHILE keep # NIL DO m := keep.next; keep.next := NIL; keep := m END;
    n := NIL; full := TRUE;
    RETURN TRUE
  END Drop;

BEGIN
  GarbageCollectedHeap.SetHeapLimit(300000);
  GarbageCollectedHeap.AddOutOfMemoryHook(Drop);
  Out.String("A");
  count := 0;
  REPEAT
    NEW(n); n.next := keep; keep := n; INC(count)
  UNTIL full;
  Out.String("B")
END heaphook.
