MODULE heapexhausted;
  (* A NEW the heap cannot satisfy (Phase 11 A13; PLAN.md, "Ongoing
     implementation enhancements", 15): the program stops with "heap
     exhausted: NEW cannot allocate the block (at <program>+0x<offset>)",
     exit status 11, unless an out-of-memory hook makes room. The heap is
     capped (8 KB chunks up to 256 KB) and filled with records that stay
     reachable, or asked for more than it holds by an open array NEW and a
     SYSTEM.NEW - one case per GarbageCollectedHeap.Allocate call site in
     the backend - or for more than any heap holds; then the hooks. The
     case is the program's argument; test.sh runs each under both size
     models. *)
  IMPORT SYSTEM, Modules, Out, GarbageCollectedHeap;
  TYPE
    Node = POINTER TO NodeDesc;
    NodeDesc = RECORD next: Node; payload: ARRAY 64 OF CHAR END;
    Vector = POINTER TO ARRAY OF LONGINT;
  VAR
    which, count, calls: LONGINT;
    limit: SYSTEM.ADDRESS;
    list, n: Node; v: Vector; p: POINTER TO NodeDesc;

  (* fills the heap with reachable records until NEW traps, or until
     count records when a hook keeps making room *)
  PROCEDURE Fill(most: LONGINT);
  BEGIN
    count := 0; list := NIL;
    REPEAT
      NEW(n); n.next := list; list := n; INC(count);
      IF count = 1000 THEN Out.String("1000 records, ") END
    UNTIL count = most
  END Fill;

  (* raises the limit by 64 KB, the first four times *)
  PROCEDURE Raise(size: SYSTEM.ADDRESS): BOOLEAN;
  BEGIN
    INC(calls);
    IF calls > 4 THEN RETURN FALSE END;
    INC(limit, 65536); GarbageCollectedHeap.SetHeapLimit(limit);
    Out.String("raised ");
    RETURN TRUE
  END Raise;

  (* drops the list: room the collection finds. It is unlinked node by
     node, since the stack is scanned conservatively: a stale word that
     still holds a node (on i386 one does) then keeps that node, not the
     rest of the list *)
  PROCEDURE Drop(size: SYSTEM.ADDRESS): BOOLEAN;
    VAR m: Node;
  BEGIN
    IF size = SIZE(NodeDesc) THEN Out.String("Drop ") ELSE Out.String("Drop(?) ") END;
    WHILE list # NIL DO m := list.next; list.next := NIL; list := m END;
    n := NIL; RETURN TRUE
  END Drop;

  PROCEDURE First(size: SYSTEM.ADDRESS): BOOLEAN;
  BEGIN Out.String("First "); RETURN FALSE
  END First;

  PROCEDURE Second(size: SYSTEM.ADDRESS): BOOLEAN;
  BEGIN Out.String("Second "); RETURN FALSE
  END Second;

  PROCEDURE Third(size: SYSTEM.ADDRESS): BOOLEAN;
  BEGIN Out.String("Third "); RETURN FALSE
  END Third;

  (* a hook that allocates *)
  PROCEDURE Allocates(size: SYSTEM.ADDRESS): BOOLEAN;
    VAR q: Node;
  BEGIN
    Out.String("Allocates "); NEW(q); RETURN q # NIL
  END Allocates;

  PROCEDURE H1(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H1;
  PROCEDURE H2(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H2;
  PROCEDURE H3(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H3;
  PROCEDURE H4(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H4;
  PROCEDURE H5(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H5;
  PROCEDURE H6(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H6;
  PROCEDURE H7(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H7;
  PROCEDURE H8(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H8;
  PROCEDURE H9(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H9;
  PROCEDURE H10(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H10;
  PROCEDURE H11(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H11;
  PROCEDURE H12(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H12;
  PROCEDURE H13(size: SYSTEM.ADDRESS): BOOLEAN; BEGIN RETURN FALSE END H13;

BEGIN
  Modules.GetIntArg(1, which);
  GarbageCollectedHeap.SetChunkSize(8192);
  limit := 262144; GarbageCollectedHeap.SetHeapLimit(limit);
  CASE which OF
    0: Fill(-1)
  | 1: NEW(v, 100000); Out.String("open array allocated")
  | 2: SYSTEM.NEW(p, 1000000); Out.String("SYSTEM.NEW allocated")
  | 3: NEW(v, 10); v[9] := 7; Out.String("a small NEW works: "); Out.Int(v[9], 0)
  | 4: NEW(v, 200000000); Out.String("a NEW too large for any heap allocated")
  | 5: (* Raise makes room four times, then the NEW traps *)
       GarbageCollectedHeap.AddOutOfMemoryHook(Raise);
       Fill(-1)
  | 6: (* Drop makes room, so the NEW succeeds; added twice, called once *)
       GarbageCollectedHeap.AddOutOfMemoryHook(Drop);
       GarbageCollectedHeap.AddOutOfMemoryHook(Drop);
       Fill(10000); Out.String("10000 records")
  | 7: (* newest first; Second removed, a hook never added removed *)
       GarbageCollectedHeap.AddOutOfMemoryHook(First);
       GarbageCollectedHeap.AddOutOfMemoryHook(Second);
       GarbageCollectedHeap.AddOutOfMemoryHook(Third);
       GarbageCollectedHeap.RemoveOutOfMemoryHook(Second);
       GarbageCollectedHeap.RemoveOutOfMemoryHook(Drop);
       NEW(v, 100000)
  | 8: (* a hook's NEW traps at once *)
       GarbageCollectedHeap.AddOutOfMemoryHook(Allocates);
       NEW(v, 100000)
  | 9: (* the seventeenth hook *)
       GarbageCollectedHeap.AddOutOfMemoryHook(First);
       GarbageCollectedHeap.AddOutOfMemoryHook(Second);
       GarbageCollectedHeap.AddOutOfMemoryHook(Third);
       GarbageCollectedHeap.AddOutOfMemoryHook(H1);
       GarbageCollectedHeap.AddOutOfMemoryHook(H2);
       GarbageCollectedHeap.AddOutOfMemoryHook(H3);
       GarbageCollectedHeap.AddOutOfMemoryHook(H4);
       GarbageCollectedHeap.AddOutOfMemoryHook(H5);
       GarbageCollectedHeap.AddOutOfMemoryHook(H6);
       GarbageCollectedHeap.AddOutOfMemoryHook(H7);
       GarbageCollectedHeap.AddOutOfMemoryHook(H8);
       GarbageCollectedHeap.AddOutOfMemoryHook(H9);
       GarbageCollectedHeap.AddOutOfMemoryHook(H10);
       GarbageCollectedHeap.AddOutOfMemoryHook(H11);
       GarbageCollectedHeap.AddOutOfMemoryHook(H12);
       GarbageCollectedHeap.AddOutOfMemoryHook(H13);
       Out.String("16 hooks; ");
       GarbageCollectedHeap.AddOutOfMemoryHook(Drop);
       Out.String("17 hooks")
  END;
  IF which = 5 THEN Out.String("not reached") END;
  Out.Ln
END heapexhausted.
