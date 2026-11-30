MODULE CollectOut;

  (* PLAN.md Phase 16 step 4: rtl/vax's GarbageCollectedHeap, the same
     output from the LLVM backend's collector. Far more is allocated than
     the guest's paging file quota (5 MB) allows at once, while what a
     module variable, a local, an array of pointers and a list too deep
     for the mark stack hold must survive; finalizers run; and at a heap
     ceiling NEW calls an out-of-memory hook, which drops the live data,
     after which it allocates again. *)

  IMPORT SYSTEM, Out, GarbageCollectedHeap;

  TYPE
    Node = POINTER TO NodeDesc;
    NodeDesc = RECORD value: LONGINT; next: Node; pad: ARRAY 100 OF CHAR END;
    Bytes = POINTER TO ARRAY OF CHAR;
    Nodes = POINTER TO ARRAY OF Node;

  VAR
    list, held, fresh: Node;
    table: Nodes;
    finalized, count: LONGINT;
    full, whole: BOOLEAN;

  PROCEDURE Finalize(obj: SYSTEM.PTR);
  BEGIN
    INC(finalized)
  END Finalize;

  PROCEDURE Build(n: LONGINT): Node;
    VAR head, p: Node; i: LONGINT;
  BEGIN
    head := NIL;
    FOR i := 1 TO n DO NEW(p); p.value := i; p.next := head; head := p END;
    RETURN head
  END Build;

  PROCEDURE Sum(p: Node): LONGINT;
    VAR s: LONGINT;
  BEGIN
    s := 0;
    WHILE p # NIL DO s := s + p.value; p := p.next END;
    RETURN s
  END Sum;

  PROCEDURE Line(text: ARRAY OF CHAR; n: LONGINT);
  BEGIN
    Out.String(text); Out.Int(n, 0); Out.Ln
  END Line;

  PROCEDURE YesNo(text: ARRAY OF CHAR; b: BOOLEAN);
  BEGIN
    Out.String(text);
    IF b THEN Out.String("yes") ELSE Out.String("no") END;
    Out.Ln
  END YesNo;

  (* 40 MB of garbage, while local holds a list only this frame knows *)
  PROCEDURE Churn(rounds: LONGINT);
    VAR i: LONGINT; b: Bytes; local: Node;
  BEGIN
    local := Build(100);
    FOR i := 1 TO rounds DO NEW(b, 4000); b[0] := "x"; b[3999] := "y" END;
    Line("local list's sum: ", Sum(local))
  END Churn;

  (* ten objects with finalizers, unreachable once this returns *)
  PROCEDURE Garbage;
    VAR p: Node; i: LONGINT;
  BEGIN
    FOR i := 1 TO 10 DO NEW(p); GarbageCollectedHeap.RegisterFinalizer(p, Finalize) END
  END Garbage;

  PROCEDURE TableSum(): LONGINT;
    VAR i, s: LONGINT;
  BEGIN
    s := 0;
    FOR i := 0 TO LEN(table^) - 1 DO s := s + Sum(table[i]) END;
    RETURN s
  END TableSum;

  (* Ceiling's out-of-memory hook: notes that it was called, and whether
     the list held made is whole, then drops the list, so that the NEW
     that called it succeeds. The list is unlinked node by node: a stale
     word on the stack that still holds a node (on i386 one does) then
     keeps that node, not the rest of the list *)
  PROCEDURE Drop(size: SYSTEM.ADDRESS): BOOLEAN;
    VAR p: Node;
  BEGIN
    full := TRUE;
    whole := Sum(held) = count;
    WHILE held # NIL DO p := held.next; held.next := NIL; held := p END;
    fresh := NIL;
    RETURN TRUE
  END Drop;

  (* Under a ceiling of 1 MB more than the heap has, a list held by held
     is grown until the heap is full and NEW calls Drop. Each node is
     made in fresh, not a local the hook could not clear: the stack is
     scanned conservatively, and a pointer left in this frame would keep
     the list. *)
  PROCEDURE Ceiling;
  BEGIN
    GarbageCollectedHeap.SetHeapLimit(GarbageCollectedHeap.HeapBytes() + 1048576);
    GarbageCollectedHeap.AddOutOfMemoryHook(Drop);
    held := NIL; count := 0;
    REPEAT
      NEW(fresh); fresh.value := 1; fresh.next := held; held := fresh; INC(count)
    UNTIL full;
    YesNo("NEW called the hook under a ceiling: ", full);
    YesNo("the list it made is whole: ", whole);
    YesNo("NEW allocates once it is dropped: ", fresh # NIL)
  END Ceiling;

  PROCEDURE Run;
    VAR i: LONGINT;
  BEGIN
    (* a mark stack of four entries, overflowed by the table *)
    GarbageCollectedHeap.SetMarkStackCapacity(4);
    list := Build(1000);
    NEW(table, 50);
    FOR i := 0 TO 49 DO table[i] := Build(10) END;
    Garbage;
    Churn(10000);
    Line("module list's sum: ", Sum(list));
    Line("table's sum: ", TableSum());
    GarbageCollectedHeap.Collect;
    YesNo("collected: ", GarbageCollectedHeap.CollectionCount() > 1);
    Line("finalized: ", finalized);
    YesNo("heap under 2 MB: ", GarbageCollectedHeap.HeapBytes() < 2097152);
    Ceiling
  END Run;

BEGIN
  Run
END CollectOut.
