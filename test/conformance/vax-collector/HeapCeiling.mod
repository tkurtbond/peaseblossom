MODULE HeapCeiling;

  (* PLAN.md Phase 16 step 4, on VAX/VMS only: the collector's own
     ceiling, three quarters of the paging file quota left when it
     starts, stops the heap before VMS refuses it memory. A list is grown
     until NEW calls an out-of-memory hook; the heap then holds more than
     half of what was left and no more than three quarters. The hook drops
     the list, so that the NEW succeeds. *)

  IMPORT SYSTEM, Out, GarbageCollectedHeap;

  TYPE
    Node = POINTER TO NodeDesc;
    NodeDesc = RECORD next: Node; pad: ARRAY 4000 OF CHAR END;

  VAR head, p: Node; left, heapBytes: SYSTEM.ADDRESS; full: BOOLEAN;

  PROCEDURE ["VMS", "POC_PAGE_FILE_LEFT"] PageFileLeft(): SYSTEM.ADDRESS;

  PROCEDURE YesNo(text: ARRAY OF CHAR; b: BOOLEAN);
  BEGIN
    Out.String(text);
    IF b THEN Out.String("yes") ELSE Out.String("no") END;
    Out.Ln
  END YesNo;

  (* the out-of-memory hook: the heap's size when it is full, then the
     list dropped *)
  PROCEDURE Drop(size: SYSTEM.ADDRESS): BOOLEAN;
  BEGIN
    full := TRUE;
    heapBytes := GarbageCollectedHeap.HeapBytes();
    head := NIL; p := NIL;
    RETURN TRUE
  END Drop;

BEGIN
  left := PageFileLeft();
  GarbageCollectedHeap.AddOutOfMemoryHook(Drop);
  REPEAT NEW(p); p.next := head; head := p UNTIL full;
  YesNo("NEW called the hook: ", full);
  YesNo("the heap holds more than half the quota left: ", heapBytes > left DIV 2);
  YesNo("and no more than three quarters: ", heapBytes <= left DIV 4 * 3)
END HeapCeiling.
