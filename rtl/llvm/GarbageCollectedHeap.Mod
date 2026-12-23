MODULE GarbageCollectedHeap;

  (* PLAN.md Phase 9 step 4: the bespoke mark-sweep collector every
     LLVM-targeted program that allocates on the heap links in. Written
     as ordinary Oberon-2 over SYSTEM.ADDRESS - no pointer variables, no
     NEW - so it can be compiled by poc itself, and depends on the C
     library only for calloc (chunk memory) and LLVM's own
     llvm.eh.unwind.init (register spilling). Its part in C,
     GarbageCollectedHeap.c, reads the stack's words for memcheck when the
     program runs under valgrind, and nothing else.

     HEAP SHAPE. Memory comes from calloc in *chunks*. A chunk holds, in
     order: a small header (the ChunkNext.. words below), a *start map* -
     one byte per 16-byte granule of the block area, non-zero where a
     block starts - and the block area itself. Blocks are whole multiples
     of the 16-byte granule:

       block + 0           header word: size * 4 + inUse * 2 + marked,
                           where size is the object's data size in bytes
                           for an allocated block, the whole block's
                           size in bytes for a free one
       block + word        the tag word: 0, or the address of a type
                           descriptor (LLVMCodeGenerator.Mod's "tag" -
                           see the section on run-time type descriptors
                           there for the layout this file reads)
       block + 2 * word    the object's data; Allocate returns this
                           address, so an object's tag sits at
                           address - word, where the report's own
                           v^.tag expects it

     A free block reuses its first two words for the header and a link to
     the next free block. The block area of a chunk is used from the
     bottom (a *bump pointer* moves up as fresh blocks are cut), and swept
     memory goes onto free lists, which are tried before the bump pointers.

     FREE LISTS (Phase 11 D15, 2026-09-26). One list for each block size up to
     smallBlockBytes (16, 32, .. 512 bytes: the size classes), every block
     on it exactly that size. Bigger blocks are in bins, each one list
     (2026-12-23): bin 0 those up to twice smallBlockBytes, each later bin
     those up to twice the one before, the last bin every block bigger
     still. A small request takes the head of its own class's list; if
     that is empty, it splits the first block of the next larger class
     that has one, or else of the first bin that has one. A big request
     splits the first block of a bin past its own, where every block is
     large enough, and only if there is none searches its own bin,
     first-fit. The rest of a split block goes onto the list of its own
     size. Until the bins, every bigger block was on one list searched
     first-fit, and polout's PDF output, whose PostScript dictionaries are
     2560-byte tables, spent 30% of its time walking it. Until D15 all free memory
     was on one address-ordered list searched first-fit, whose walk past
     blocks too small for the request was 20-30% of the Stage 1 poc's time
     compiling itself, and grew with any change in the mix of sizes it
     allocated.

     TRACING. What a live object's outgoing pointers are comes from its
     tag: a descriptor's `size` (one element's bytes), `ptrCount` and
     pointer-offset table. An object may be several elements of that
     description end to end (an array of records) - the block's data size
     divided by `size` is the element count. A tag of 0 marks an object
     with no pointers in it. Module-level pointer variables come from the
     per-module root tables registered in ModuleTable. And - since poc has
     no stack maps - the machine stack is scanned *conservatively*: any
     word on it that points anywhere into an allocated block, interior
     included, keeps that block alive. The registers are spilled into the
     collector's own frame first (llvm.eh.unwind.init). The base of the
     stack is what the program's `main` reports through SetStackBase, so
     a program whose `main` does not is scanned by roots only.

     Marking uses an explicit mark stack (a calloc'd array, so a long list
     cannot overflow the machine stack). One that is full is doubled
     (GrowMarkStack, 2026-12-23), unless the program or the environment
     set its size. If it overflows all the same, marking falls back to re-tracing every marked block until a pass overflows
     nothing - slow, but exact.

     THE POLICY. A collection runs when neither the free list nor a bump
     pointer can supply a request. If it leaves the block area smaller
     than twice the live data (the growth factor, 200 per cent by
     default: SetGrowthFactor), the heap grows by one chunk big enough to
     make it so (GrowAfterCollection), or, when the
     ceiling (SetHeapLimit) or calloc refuses that, by as much as they
     allow (GrowBy); if the request is still unsatisfied, by a chunk that
     holds it. At the ceiling, a collection that leaves under 2% of the
     block area free is futile, and the fifth in a row gives up
     (SetFutileCollectionLimit): otherwise a program whose live data
     nearly fills the ceiling would collect for every few bytes it got,
     for minutes, before a NEW found nothing at all. When the ceiling
     stops it, or futile collections do, Allocate calls the
     out-of-memory hooks (AddOutOfMemoryHook), newest first, collecting
     and trying again after each that answers TRUE, and when none has made
     room it traps 11 (OutOfMemory, in GarbageCollectedHeap.c): a NEW never
     leaves NIL (PLAN.md, "Ongoing implementation enhancements", 15). So
     the heap grows geometrically, and between two collections the program
     allocates at least as much as survived the first one: the tracing, which costs in proportion to the live data,
     is paid for by that allocation. Until 2026-09-26 (Phase 11 D14) the
     heap grew by one default chunk whenever a collection left under a
     quarter free, so a program whose live data kept growing was traced
     once for every 256 KB it grew - 172 full collections for the Stage 1
     poc compiling itself, 69% of their time spent tracing. Nothing moves,
     and chunks are never given back.

     FINDING A CHUNK. Every word the marker looks at - each conservative
     stack word and each pointer a traced block holds - needs the chunk it
     lies in (ChunkOf). The chunks are also kept in a table ordered by
     address and binary-searched (Phase 11 A15, 2026-09-25): until then
     ChunkOf walked the chunk list, and in the Stage 1 poc compiling
     itself that walk was 87% of all the instructions it ran. Chunks never
     move or overlap, and the table only grows, when a chunk is added.
     The search orders addresses as unsigned numbers: SYSTEM.ADDRESS is
     signed, so each address is first turned into a key by adding
     MIN(SYSTEM.ADDRESS), which flips its top bit (the addition wraps) and
     so maps unsigned order onto signed order. Ordered as signed numbers, a
     chunk straddling the middle of a 32-bit address space - which OpenBSD
     i386's calloc can hand out - would have its upper part missed, and the
     objects there freed while still in use.

     FINALIZATION (PLAN.md Phase 12 step 5c, from voc's Heap; decided with
     the user 2026-10-02). RegisterFinalizer(obj, finalize) has finalize
     called with obj once obj can no longer be reached, after the
     collection that finds it so. The table of registered objects is
     calloc'd memory, which nothing scans, so it does not keep them
     alive. After marking, every registered object left unmarked moves to
     the pending table, and then the pending objects are marked as roots
     are, with everything they reach: their memory, and what a finalizer
     may still read through them, survives the sweep. Each finalizer is
     taken off the pending table before it is called, after the
     collection has finished, so it may allocate, collect, register
     again, or store obj where it is reachable again (it is not called a
     second time). The objects found unreachable by one collection are
     finalized newest registered first, as voc's are.

     And when the program ends, by returning from its main module's
     body, HALT, ASSERT, a trap or Platform.Exit, every object still
     registered or pending is finalized, newest first, reachable or not:
     the first registration hands FinalizeAtExit to the C library's
     atexit, and every one of those ends with exit(). voc runs them at the
     same points, except Platform.Exit, and before a trap's message
     rather than after it (vishap-bugs D13). A program killed by a
     signal (SIGFPE, a division by zero on x86; SIGSEGV) runs none. A
     finalizer that traps while the program is ending calls exit() a
     second time, which C leaves undefined; the C libraries of the four
     systems run the remaining handlers.

     LIMITS worth knowing. One object may not exceed maxObjectSize bytes. A pointer the compiler has shifted, masked or
     split is invisible to a conservative scan; poc's own output never
     does that. *)

  IMPORT SYSTEM, ModuleTable;

  CONST
    granule = 16;
    (* header word = data or block size * sizeUnit + flag bits *)
    sizeUnit = 4;
    markFlag = 1;
    inUseFlag = 2;
    maxObjectSize = 134217728; (* 2^27; keeps size * sizeUnit inside a signed 32-bit word *)
    defaultChunkBytes = 262144;
    (* SetFutileCollectionLimit's defaults: podoc's measurement, PLAN.md,
       "Ongoing implementation enhancements", 16 *)
    defaultFutileFreePercent = 2;
    defaultFutileInARow = 5;
    defaultGrowthPercent = 200;
    maxChunkBytes = 268435456; (* 2^28; keeps a whole free block's size * sizeUnit in range too *)
    defaultHeapLimit = 1073741824;
    defaultMarkStackEntries = 16384;
    hookTableSize = 16; (* AddOutOfMemoryHook's table *)
    (* the biggest block with a size class of its own; classes are
       1 .. smallClasses, a block's size DIV granule *)
    smallBlockBytes = 512;
    smallClasses = smallBlockBytes DIV granule;
    bigBins = 24; (* the bins of bigger blocks: FREE LISTS above *)
    (* a chunk's own header, in words from the chunk's start *)
    chunkNext = 0; (* the next chunk, 0 for the last *)
    chunkTotalBytes = 1;
    chunkStartMap = 2; (* address of the start map *)
    chunkFirstBlock = 3;
    chunkBump = 4; (* address just past the last block cut so far *)
    chunkLimit = 5; (* end of the block area *)
    chunkHeaderBytes = 64;
    chunkSlack = 96; (* alignment padding plus rounding, in AddChunk's arithmetic *)

  VAR
    word: SYSTEM.ADDRESS; (* SIZE(SYSTEM.ADDRESS), set by the module body *)
    orderBias: SYSTEM.ADDRESS; (* MIN(SYSTEM.ADDRESS), set by the module body *)
    chunkHead, chunkTail: SYSTEM.ADDRESS;
    (* every chunk's key (its address + orderBias), in ascending order: a
       calloc'd array of chunkTableCount words with room for
       chunkTableCapacity *)
    chunkTable, chunkTableCount, chunkTableCapacity: SYSTEM.ADDRESS;
    (* the keys of the lowest first block and of the highest block-area end
       of all chunks (equal, an empty range, while there are none) *)
    heapLowestKey, heapHighestKey: SYSTEM.ADDRESS;
    (* the free lists: freeLists[c] heads the list of blocks of c granules
       (1 <= c <= smallClasses), bigFree[b] that of the bigger blocks of
       bin b (BinOf) *)
    freeLists: ARRAY smallClasses + 1 OF SYSTEM.ADDRESS;
    bigFree: ARRAY bigBins OF SYSTEM.ADDRESS;
    totalChunkBytes: SYSTEM.ADDRESS; (* what has been asked of calloc, for the ceiling *)
    blockAreaBytes: SYSTEM.ADDRESS; (* the sum of every chunk's block area *)
    heapLimit, chunkBytes: SYSTEM.ADDRESS;
    stackBase: SYSTEM.ADDRESS;
    (* whether the program runs under valgrind, asked by Collect's first
       call (valgrindChecked) *)
    underValgrind, valgrindChecked: BOOLEAN;
    stackScanner: PROCEDURE; (* Coroutines' scan of the suspended stacks *)
    finalizersRunning: LONGINT; (* the finalizer calls under way, for Coroutines *)
    markStack, markStackCapacity, markStackCount: SYSTEM.ADDRESS;
    markStackOverflowed: BOOLEAN;
    markStackFixed: BOOLEAN; (* its size was set, so it does not grow *)
    collecting: BOOLEAN;
    collections: LONGINT;
    (* the futile collections in a row (CollectAndTake), and the rule's
       settings (SetFutileCollectionLimit); futileFreePercent 0 is off *)
    futileCount, futileFreePercent, futileInARow: LONGINT;
    (* the block area a collection aims for, per cent of the live data
       (GrowAfterCollection, SetGrowthFactor) *)
    growthPercent: SYSTEM.ADDRESS;
    liveBytesAtLastCollection: SYSTEM.ADDRESS;
    liveBytesAccumulator: SYSTEM.ADDRESS;
    (* FINALIZATION above: calloc'd tables of entries of two words each,
       the object's address and its finalizer, in the order registered *)
    registered, registeredCount, registeredCapacity: SYSTEM.ADDRESS;
    pending, pendingCount, pendingCapacity: SYSTEM.ADDRESS;
    exitHandlerSet: BOOLEAN;

  TYPE
    (* called with an object the collector found unreachable (RegisterFinalizer) *)
    Finalizer* = PROCEDURE (obj: SYSTEM.PTR);
    (* called with each allocated block's tag, data bytes and block bytes
       (Census); types a program in strict Oberon2.pdf can name *)
    CensusVisitor* = PROCEDURE (tag: SYSTEM.PTR; dataBytes, blockBytes: LONGINT);
    ExitHandler = PROCEDURE;
    (* called by Collect after it scans the machine stack (SetStackScanner) *)
    StackScanner* = PROCEDURE;
    (* called by Allocate when it finds no memory for a block of size data
       bytes (AddOutOfMemoryHook); TRUE when it has made room *)
    OutOfMemoryHook* = PROCEDURE (size: SYSTEM.ADDRESS): BOOLEAN;

  VAR
    (* OUT OF MEMORY: the hooks AddOutOfMemoryHook added, oldest first, and
       whether one is running, when Allocate traps at once *)
    hooks: ARRAY hookTableSize OF OutOfMemoryHook;
    hookCount: LONGINT;
    inHook: BOOLEAN;

  CONST
    (* SETTINGS FROM THE ENVIRONMENT (ReadEnvironment): the elements of
       fromEnvironment, one for each setting a name gave, whose setter
       then changes nothing *)
    limitSetting = 0;
    chunkSetting = 1;
    growthSetting = 2;
    futileSetting = 3;
    markStackSetting = 4;
    maxInARow = 2147483647;

  TYPE
    SettingText = ARRAY 256 OF CHAR;

  VAR
    fromEnvironment: SET;
    maxAddress: SYSTEM.ADDRESS; (* MAX(SYSTEM.ADDRESS), set by the module body *)
    (* the value ReadSetting found, 0X-terminated; settingTooLong when it
       did not fit, and scanPosition, the next character to scan *)
    settingText: SettingText;
    settingTooLong: BOOLEAN;
    scanPosition: LONGINT;
    (* Warn's line *)
    message: SettingText;
    messageLength: SYSTEM.INT32;

  PROCEDURE ["C", "calloc"] CAllocate(count, size: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
  PROCEDURE ["C", "free"] CFree(block: SYSTEM.ADDRESS);
  PROCEDURE ["C", "llvm.eh.unwind.init"] SpillRegisters;
  PROCEDURE ["C", "atexit"] AtExit(handler: ExitHandler): SYSTEM.INT32;
  (* in GarbageCollectedHeap.c: trap 11, a NEW that found no memory and
     returns to caller (inHook 1 if the NEW was in a hook), and trap 21 *)
  PROCEDURE ["C", "GarbageCollectedHeap.OutOfMemory"] OutOfMemory(caller: SYSTEM.ADDRESS; inHook: SYSTEM.INT32);
  PROCEDURE ["C", "GarbageCollectedHeap.-hook-table-full"] HookTableFull;
  PROCEDURE ["C", "getenv"] CGetEnv(name: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
  PROCEDURE ["C", "write"] SysWrite(descriptor: SYSTEM.INT32; buffer, count: SYSTEM.ADDRESS);

  (* ---- word and byte access ---- *)

  PROCEDURE ["C", "GarbageCollectedHeap.-under-valgrind"] UnderValgrind(): SYSTEM.INT32;
  PROCEDURE ["C", "GarbageCollectedHeap.-defined-word"] DefinedWord(address: SYSTEM.ADDRESS): SYSTEM.ADDRESS;

  PROCEDURE GetWord(address: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
    VAR value: SYSTEM.ADDRESS;
  BEGIN
    SYSTEM.GET(address, value);
    RETURN value
  END GetWord;

  PROCEDURE PutWord(address, value: SYSTEM.ADDRESS);
  BEGIN
    SYSTEM.PUT(address, value)
  END PutWord;

  PROCEDURE GetByte(address: SYSTEM.ADDRESS): CHAR;
    VAR value: CHAR;
  BEGIN
    SYSTEM.GET(address, value);
    RETURN value
  END GetByte;

  PROCEDURE PutByte(address: SYSTEM.ADDRESS; value: CHAR);
  BEGIN
    SYSTEM.PUT(address, value)
  END PutByte;

  PROCEDURE ChunkField(chunk: SYSTEM.ADDRESS; field: INTEGER): SYSTEM.ADDRESS;
  BEGIN
    RETURN GetWord(chunk + field * word)
  END ChunkField;

  PROCEDURE SetChunkField(chunk: SYSTEM.ADDRESS; field: INTEGER; value: SYSTEM.ADDRESS);
  BEGIN
    PutWord(chunk + field * word, value)
  END SetChunkField;

  (* ---- block headers ---- *)

  PROCEDURE IsInUse(header: SYSTEM.ADDRESS): BOOLEAN;
  BEGIN
    RETURN (header DIV inUseFlag) MOD 2 = 1
  END IsInUse;

  PROCEDURE IsMarked(header: SYSTEM.ADDRESS): BOOLEAN;
  BEGIN
    RETURN header MOD 2 = 1
  END IsMarked;

  (* The whole block size an object of dataSize bytes occupies: its two
     header words plus its data, rounded up to the granule. *)
  PROCEDURE BlockBytesFor(dataSize: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
    VAR bytes: SYSTEM.ADDRESS;
  BEGIN
    bytes := dataSize + 2 * word;
    RETURN ((bytes + granule - 1) DIV granule) * granule
  END BlockBytesFor;

  (* The size in bytes of the block whose header word is header. *)
  PROCEDURE BlockBytesOf(header: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
  BEGIN
    IF IsInUse(header) THEN RETURN BlockBytesFor(header DIV sizeUnit)
    ELSE RETURN header DIV sizeUnit
    END
  END BlockBytesOf;

  (* ---- the start map ---- *)

  PROCEDURE SetStartBit(chunk, block: SYSTEM.ADDRESS; present: BOOLEAN);
    VAR index: SYSTEM.ADDRESS; flag: CHAR;
  BEGIN
    index := (block - ChunkField(chunk, chunkFirstBlock)) DIV granule;
    IF present THEN flag := 1X ELSE flag := 0X END;
    PutByte(ChunkField(chunk, chunkStartMap) + index, flag)
  END SetStartBit;

  (* ---- chunks ---- *)

  (* The chunk whose used block area (below its bump pointer) holds
     address, or 0: the last chunk in chunkTable that starts at or below
     address, by binary search over the keys (FINDING A CHUNK above), if
     address is below its bump pointer. A
     word outside every chunk's block area - most non-pointers are small
     numbers - is turned away before the search, and the search reads the
     table with SYSTEM.GET, since poc does not inline GetWord. The final
     test is an offset from the chunk's first block, as before. *)
  PROCEDURE ChunkOf(address: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
    VAR key, low, high, middle, chunkKey, chunk, first, offset: SYSTEM.ADDRESS;
  BEGIN
    key := address + orderBias;
    IF (key < heapLowestKey) OR (key >= heapHighestKey) THEN RETURN 0 END;
    low := 0; high := chunkTableCount; (* the answer's index is below high *)
    WHILE high - low > 1 DO
      middle := (low + high) DIV 2;
      SYSTEM.GET(chunkTable + middle * word, chunkKey);
      IF chunkKey <= key THEN low := middle ELSE high := middle END
    END;
    SYSTEM.GET(chunkTable + low * word, chunkKey);
    IF chunkKey > key THEN RETURN 0 END;
    chunk := chunkKey - orderBias;
    first := ChunkField(chunk, chunkFirstBlock);
    offset := address - first;
    IF (offset >= 0) & (offset < ChunkField(chunk, chunkBump) - first) THEN RETURN chunk END;
    RETURN 0
  END ChunkOf;

  (* Enters chunk's key into chunkTable in order, growing the table
     (doubled, copied, the old one freed) when it is full; FALSE if calloc
     refuses. *)
  PROCEDURE EnterChunk(chunk: SYSTEM.ADDRESS): BOOLEAN;
    VAR bigger, capacity, index, k, key: SYSTEM.ADDRESS;
  BEGIN
    IF chunkTableCount = chunkTableCapacity THEN
      capacity := 2 * chunkTableCapacity;
      IF capacity < 64 THEN capacity := 64 END;
      bigger := CAllocate(capacity, word);
      IF bigger = 0 THEN RETURN FALSE END;
      FOR k := 0 TO chunkTableCount - 1 DO
        PutWord(bigger + k * word, GetWord(chunkTable + k * word))
      END;
      IF chunkTable # 0 THEN CFree(chunkTable) END;
      chunkTable := bigger; chunkTableCapacity := capacity
    END;
    key := chunk + orderBias;
    index := chunkTableCount;
    WHILE (index > 0) & (GetWord(chunkTable + (index - 1) * word) > key) DO
      PutWord(chunkTable + index * word, GetWord(chunkTable + (index - 1) * word));
      DEC(index)
    END;
    PutWord(chunkTable + index * word, key);
    INC(chunkTableCount);
    RETURN TRUE
  END EnterChunk;

  (* The start of the block of chunk that contains address, or 0 if
     address lies in the used area of no block (it cannot: every byte
     below the bump pointer belongs to some block, so 0 means "before the
     first block", unreachable for a caller that got chunk from ChunkOf). *)
  PROCEDURE FindBlock(chunk, address: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
    VAR first, map, index: SYSTEM.ADDRESS;
  BEGIN
    first := ChunkField(chunk, chunkFirstBlock);
    map := ChunkField(chunk, chunkStartMap);
    index := (address - first) DIV granule;
    WHILE index >= 0 DO
      IF GetByte(map + index) # 0X THEN RETURN first + index * granule END;
      DEC(index)
    END;
    RETURN 0
  END FindBlock;

  (* Obtains a chunk with room for at least one block of blockBytes and
     links it in; FALSE (and no change) if calloc refuses or the ceiling
     would be passed. *)
  PROCEDURE AddChunk(blockBytes: SYSTEM.ADDRESS): BOOLEAN;
    VAR
      bytes, raw, chunk, granules, mapBytes, first: SYSTEM.ADDRESS;
  BEGIN
    (* every granule of block area costs 16 bytes plus one map byte *)
    bytes := (blockBytes DIV granule) * (granule + 1) + chunkHeaderBytes + chunkSlack;
    IF bytes < chunkBytes THEN bytes := chunkBytes END;
    IF totalChunkBytes + bytes > heapLimit THEN RETURN FALSE END;
    raw := CAllocate(1, bytes + granule);
    IF raw = 0 THEN RETURN FALSE END;
    chunk := ((raw + granule - 1) DIV granule) * granule;
    IF ~EnterChunk(chunk) THEN CFree(raw); RETURN FALSE END;
    granules := (bytes - chunkHeaderBytes - 2 * granule) DIV (granule + 1);
    mapBytes := ((granules + granule - 1) DIV granule) * granule;
    first := chunk + chunkHeaderBytes + mapBytes;
    SetChunkField(chunk, chunkNext, 0);
    SetChunkField(chunk, chunkTotalBytes, bytes);
    SetChunkField(chunk, chunkStartMap, chunk + chunkHeaderBytes);
    SetChunkField(chunk, chunkFirstBlock, first);
    SetChunkField(chunk, chunkBump, first);
    SetChunkField(chunk, chunkLimit, first + granules * granule);
    IF (chunkTableCount = 1) OR (first + orderBias < heapLowestKey) THEN
      heapLowestKey := first + orderBias
    END;
    IF (chunkTableCount = 1) OR (first + granules * granule + orderBias > heapHighestKey) THEN
      heapHighestKey := first + granules * granule + orderBias
    END;
    IF chunkTail = 0 THEN chunkHead := chunk ELSE SetChunkField(chunkTail, chunkNext, chunk) END;
    chunkTail := chunk;
    totalChunkBytes := totalChunkBytes + bytes;
    blockAreaBytes := blockAreaBytes + granules * granule;
    futileCount := 0;
    RETURN TRUE
  END AddChunk;

  (* ---- taking blocks ---- *)

  (* The bin of a block of bytes bytes, more than smallBlockBytes. *)
  PROCEDURE BinOf(bytes: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
    VAR bin, top: SYSTEM.ADDRESS;
  BEGIN
    bin := 0; top := 2 * smallBlockBytes;
    WHILE (bytes > top) & (bin < bigBins - 1) DO INC(bin); top := 2 * top END;
    RETURN bin
  END BinOf;

  (* Puts the free block of bytes bytes at block (its start bit set) on the
     list of its size. *)
  PROCEDURE PushFree(block, bytes: SYSTEM.ADDRESS);
    VAR class, bin: SYSTEM.ADDRESS;
  BEGIN
    PutWord(block, bytes * sizeUnit);
    IF bytes <= smallBlockBytes THEN
      class := bytes DIV granule;
      PutWord(block + word, freeLists[class]); freeLists[class] := block
    ELSE
      bin := BinOf(bytes);
      PutWord(block + word, bigFree[bin]); bigFree[bin] := block
    END
  END PushFree;

  (* block, a free block of bytes bytes just taken off its list, cut to
     need bytes: the rest, if any, becomes a free block of its own. *)
  PROCEDURE SplitOff(block, bytes, need: SYSTEM.ADDRESS);
    VAR remainder: SYSTEM.ADDRESS;
  BEGIN
    IF bytes > need THEN
      remainder := block + need;
      SetStartBit(ChunkOf(remainder), remainder, TRUE);
      PushFree(remainder, bytes - need)
    END
  END SplitOff;

  (* A free block of need bytes (a multiple of granule), from the lists
     (FREE LISTS above); its start bit stays set. 0 if none. *)
  PROCEDURE TakeFromFreeList(need: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
    VAR block, previous, bytes, class, own, bin: SYSTEM.ADDRESS;
  BEGIN
    IF need <= smallBlockBytes THEN
      class := need DIV granule;
      block := freeLists[class];
      IF block # 0 THEN freeLists[class] := GetWord(block + word); RETURN block END;
      REPEAT INC(class) UNTIL (class > smallClasses) OR (freeLists[class] # 0);
      IF class <= smallClasses THEN
        block := freeLists[class];
        freeLists[class] := GetWord(block + word);
        SplitOff(block, class * granule, need);
        RETURN block
      END;
      own := -1 (* every bin's blocks are large enough *)
    ELSE
      own := BinOf(need)
    END;
    bin := own + 1;
    WHILE (bin < bigBins) & (bigFree[bin] = 0) DO INC(bin) END;
    IF bin < bigBins THEN
      block := bigFree[bin];
      bytes := GetWord(block) DIV sizeUnit;
      bigFree[bin] := GetWord(block + word);
      SplitOff(block, bytes, need);
      RETURN block
    END;
    IF own < 0 THEN RETURN 0 END;
    previous := 0; block := bigFree[own];
    WHILE block # 0 DO
      bytes := GetWord(block) DIV sizeUnit;
      IF bytes >= need THEN
        IF previous = 0 THEN bigFree[own] := GetWord(block + word)
        ELSE PutWord(previous + word, GetWord(block + word))
        END;
        SplitOff(block, bytes, need);
        RETURN block
      END;
      previous := block; block := GetWord(block + word)
    END;
    RETURN 0
  END TakeFromFreeList;

  (* A fresh block of need bytes cut from the first chunk with room. *)
  PROCEDURE TakeFromBump(need: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
    VAR chunk, bump: SYSTEM.ADDRESS;
  BEGIN
    chunk := chunkHead;
    WHILE chunk # 0 DO
      bump := ChunkField(chunk, chunkBump);
      IF ChunkField(chunk, chunkLimit) - bump >= need THEN
        SetChunkField(chunk, chunkBump, bump + need);
        SetStartBit(chunk, bump, TRUE);
        RETURN bump
      END;
      chunk := ChunkField(chunk, chunkNext)
    END;
    RETURN 0
  END TakeFromBump;

  PROCEDURE TakeBlock(need: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
    VAR block: SYSTEM.ADDRESS;
  BEGIN
    block := TakeFromFreeList(need);
    IF block = 0 THEN block := TakeFromBump(need) END;
    RETURN block
  END TakeBlock;

  (* ---- marking ---- *)

  (* Doubles the full mark stack (copied, the old one freed); FALSE, and
     no change, if its size was set or calloc refuses. *)
  PROCEDURE GrowMarkStack(): BOOLEAN;
    VAR bigger, k: SYSTEM.ADDRESS;
  BEGIN
    IF markStackFixed THEN RETURN FALSE END;
    bigger := CAllocate(2 * markStackCapacity, word);
    IF bigger = 0 THEN RETURN FALSE END;
    FOR k := 0 TO markStackCount - 1 DO
      PutWord(bigger + k * word, GetWord(markStack + k * word))
    END;
    CFree(markStack);
    markStack := bigger; markStackCapacity := 2 * markStackCapacity;
    RETURN TRUE
  END GrowMarkStack;

  (* Queues block for tracing. Once a block has been dropped for want of
     room, the marked blocks are traced again whatever happens, so the
     stack is not asked to grow until that pass. *)
  PROCEDURE PushBlock(block: SYSTEM.ADDRESS);
  BEGIN
    IF (markStackCount < markStackCapacity)
        OR ~markStackOverflowed & GrowMarkStack() THEN
      PutWord(markStack + markStackCount * word, block);
      INC(markStackCount)
    ELSE
      markStackOverflowed := TRUE
    END
  END PushBlock;

  (* Any word that may be a pointer: if it points into an allocated,
     not yet marked block, marks the block and queues it for tracing. *)
  PROCEDURE MarkCandidate(candidate: SYSTEM.ADDRESS);
    VAR chunk, block, header: SYSTEM.ADDRESS;
  BEGIN
    chunk := ChunkOf(candidate);
    IF chunk # 0 THEN
      block := FindBlock(chunk, candidate);
      IF block # 0 THEN
        header := GetWord(block);
        IF IsInUse(header) & ~IsMarked(header) THEN
          PutWord(block, header + markFlag);
          PushBlock(block)
        END
      END
    END
  END MarkCandidate;

  (* Marks everything the block's tag says its data points to. *)
  PROCEDURE TraceBlock(block: SYSTEM.ADDRESS);
    VAR
      tag, data, dataSize, elementSize, pointerCount, offsets, elements, element, index: SYSTEM.ADDRESS;
      elementBase, pointer: SYSTEM.ADDRESS;
  BEGIN
    tag := GetWord(block + word);
    IF tag = 0 THEN RETURN END;
    pointerCount := GetWord(tag + 2 * word);
    IF pointerCount <= 0 THEN RETURN END;
    dataSize := GetWord(block) DIV sizeUnit;
    data := block + 2 * word;
    elementSize := GetWord(tag);
    (* the offset table follows the three header words and BaseTypes,
       which has extLevel + 1 entries *)
    offsets := tag + (4 + GetWord(tag + word)) * word;
    IF elementSize <= 0 THEN elements := 1 ELSE elements := dataSize DIV elementSize END;
    element := 0;
    WHILE element < elements DO
      elementBase := data + element * elementSize;
      index := 0;
      WHILE index < pointerCount DO
        pointer := GetWord(elementBase + GetWord(offsets + index * word));
        (* NIL, the commonest value, needs no search for its chunk *)
        IF pointer # 0 THEN MarkCandidate(pointer) END;
        INC(index)
      END;
      INC(element)
    END
  END TraceBlock;

  PROCEDURE DrainMarkStack;
    VAR block: SYSTEM.ADDRESS;
  BEGIN
    WHILE markStackCount > 0 DO
      DEC(markStackCount);
      block := GetWord(markStack + markStackCount * word);
      TraceBlock(block)
    END
  END DrainMarkStack;

  (* One pass of the overflow fallback: traces every marked block. *)
  PROCEDURE RetraceMarkedBlocks;
    VAR chunk, block, end, header: SYSTEM.ADDRESS;
  BEGIN
    chunk := chunkHead;
    WHILE chunk # 0 DO
      block := ChunkField(chunk, chunkFirstBlock);
      end := ChunkField(chunk, chunkBump);
      WHILE end - block > 0 DO
        header := GetWord(block);
        IF IsInUse(header) & IsMarked(header) THEN
          TraceBlock(block);
          DrainMarkStack
        END;
        block := block + BlockBytesOf(header)
      END;
      chunk := ChunkField(chunk, chunkNext)
    END
  END RetraceMarkedBlocks;

  PROCEDURE MarkFromModuleTables;
    VAR table, count, index: SYSTEM.ADDRESS;
  BEGIN
    table := ModuleTable.First();
    WHILE table # 0 DO
      count := ModuleTable.SlotCount(table);
      index := 0;
      WHILE index < count DO
        MarkCandidate(GetWord(ModuleTable.Slot(table, index)));
        INC(index)
      END;
      table := ModuleTable.Next(table)
    END
  END MarkFromModuleTables;

  (* MarkRange's and MarkFromStack's loop under valgrind: each word read
     through GarbageCollectedHeap.c's DefinedWord, a copy memcheck takes
     for defined. A stack slot the program has not yet written holds
     whatever an earlier call left, which may name a live block, and
     memcheck would report every use the marking makes of it
     (doc/developer/collector-under-valgrind.md). Kept apart from the
     plain loops so that a native run pays one test per scan, not one
     per word. *)
  PROCEDURE MarkRangeDefined(low, high: SYSTEM.ADDRESS);
  BEGIN
    WHILE high - low >= word DO
      MarkCandidate(DefinedWord(low));
      low := low + word
    END
  END MarkRangeDefined;

  (* Scans the machine stack, from this frame's own local up to the base
     SetStackBase recorded. Called from Collect *after* the registers
     were spilled into Collect's frame, so that everything a caller kept
     in a register is somewhere between here and the base. *)
  PROCEDURE MarkFromStack;
    VAR marker: LONGINT; top, count, index: SYSTEM.ADDRESS;
  BEGIN
    IF stackBase = 0 THEN RETURN END;
    top := SYSTEM.ADR(marker);
    top := top - top MOD word;
    IF underValgrind THEN MarkRangeDefined(top, stackBase); RETURN END;
    count := (stackBase - top) DIV word;
    index := 0;
    WHILE index < count DO
      MarkCandidate(GetWord(top + index * word));
      INC(index)
    END
  END MarkFromStack;

  (* Drains the mark stack, then, if it overflowed, re-traces until a pass
     overflows nothing. *)
  PROCEDURE FinishMarking;
  BEGIN
    DrainMarkStack;
    WHILE markStackOverflowed DO
      markStackOverflowed := FALSE;
      RetraceMarkedBlocks
    END
  END FinishMarking;

  (* ---- finalization ---- *)

  (* Makes room in a table of two-word entries for one more, doubling it
     (copied, the old one freed); FALSE if calloc refuses. *)
  PROCEDURE RoomForEntry(VAR table, count, capacity: SYSTEM.ADDRESS): BOOLEAN;
    VAR bigger, newCapacity, k: SYSTEM.ADDRESS;
  BEGIN
    IF count = capacity THEN
      newCapacity := 2 * capacity;
      IF newCapacity < 16 THEN newCapacity := 16 END;
      bigger := CAllocate(newCapacity, 2 * word);
      IF bigger = 0 THEN RETURN FALSE END;
      FOR k := 0 TO 2 * count - 1 DO
        PutWord(bigger + k * word, GetWord(table + k * word))
      END;
      IF table # 0 THEN CFree(table) END;
      table := bigger; capacity := newCapacity
    END;
    RETURN TRUE
  END RoomForEntry;

  (* Marks each pending object from index first on, as a root. *)
  PROCEDURE MarkPending(first: SYSTEM.ADDRESS);
    VAR index: SYSTEM.ADDRESS;
  BEGIN
    index := first;
    WHILE index < pendingCount DO
      MarkCandidate(GetWord(pending + 2 * index * word));
      INC(index)
    END
  END MarkPending;

  (* After marking: every registered object left unmarked moves, in order,
     to the pending table - or, if that cannot grow, stays registered for
     a later collection - and is then marked with all it reaches, so the
     sweep frees neither. *)
  PROCEDURE FindUnreachable;
    VAR index, kept, entry, object, firstNew: SYSTEM.ADDRESS;
  BEGIN
    firstNew := pendingCount;
    index := 0; kept := 0;
    WHILE index < registeredCount DO
      entry := registered + 2 * index * word;
      object := GetWord(entry);
      IF ~IsMarked(GetWord(object - 2 * word))
          & RoomForEntry(pending, pendingCount, pendingCapacity) THEN
        PutWord(pending + 2 * pendingCount * word, object);
        PutWord(pending + (2 * pendingCount + 1) * word, GetWord(entry + word));
        INC(pendingCount)
      ELSE
        MarkCandidate(object);
        PutWord(registered + 2 * kept * word, object);
        PutWord(registered + (2 * kept + 1) * word, GetWord(entry + word));
        INC(kept)
      END;
      INC(index)
    END;
    registeredCount := kept;
    MarkPending(firstNew);
    FinishMarking
  END FindUnreachable;

  (* Calls the finalizer of the last entry of a table, taken off it
     first. *)
  PROCEDURE FinalizeLast(table: SYSTEM.ADDRESS; VAR count: SYSTEM.ADDRESS);
    VAR object: SYSTEM.ADDRESS; finalize: Finalizer;
  BEGIN
    DEC(count);
    object := GetWord(table + 2 * count * word);
    SYSTEM.GET(table + (2 * count + 1) * word, finalize);
    INC(finalizersRunning);
    finalize(SYSTEM.VAL(SYSTEM.PTR, object));
    DEC(finalizersRunning)
  END FinalizeLast;

  (* Runs the finalizers of the pending objects, newest first. *)
  PROCEDURE RunPending;
  BEGIN
    WHILE pendingCount > 0 DO FinalizeLast(pending, pendingCount) END
  END RunPending;

  (* ---- sweeping ---- *)

  PROCEDURE EndRun(chunk, runStart, runBytes: SYSTEM.ADDRESS; reachesBump: BOOLEAN);
  BEGIN
    IF runStart = 0 THEN RETURN END;
    IF reachesBump THEN
      (* the run is the top of the used area: give it back to the bump pointer *)
      SetStartBit(chunk, runStart, FALSE);
      SetChunkField(chunk, chunkBump, runStart)
    ELSE
      PushFree(runStart, runBytes)
    END
  END EndRun;

  (* Walks one chunk's blocks in address order, clearing survivors' marks
     and coalescing every run of dead or already-free blocks into one
     free block (or back into the bump area, at the top of the chunk). *)
  PROCEDURE SweepChunk(chunk: SYSTEM.ADDRESS);
    VAR block, end, header, bytes, runStart, runBytes: SYSTEM.ADDRESS;
  BEGIN
    block := ChunkField(chunk, chunkFirstBlock);
    end := ChunkField(chunk, chunkBump);
    runStart := 0; runBytes := 0;
    WHILE end - block > 0 DO
      header := GetWord(block);
      bytes := BlockBytesOf(header);
      IF IsInUse(header) & IsMarked(header) THEN
        PutWord(block, header - markFlag);
        liveBytesAccumulator := liveBytesAccumulator + bytes;
        EndRun(chunk, runStart, runBytes, FALSE);
        runStart := 0; runBytes := 0
      ELSIF runStart = 0 THEN
        runStart := block; runBytes := bytes
      ELSE
        SetStartBit(chunk, block, FALSE);
        runBytes := runBytes + bytes
      END;
      block := block + bytes
    END;
    EndRun(chunk, runStart, runBytes, TRUE)
  END SweepChunk;

  PROCEDURE Sweep;
    VAR chunk: SYSTEM.ADDRESS; class, bin: INTEGER;
  BEGIN
    FOR class := 0 TO smallClasses DO freeLists[class] := 0 END;
    FOR bin := 0 TO bigBins - 1 DO bigFree[bin] := 0 END;
    liveBytesAccumulator := 0;
    chunk := chunkHead;
    WHILE chunk # 0 DO
      SweepChunk(chunk);
      chunk := ChunkField(chunk, chunkNext)
    END;
    liveBytesAtLastCollection := liveBytesAccumulator
  END Sweep;

  (* ---- the public interface ---- *)

  (* One full collection: roots, then the machine stack, then whatever
     they reach, then the sweep. Called by Allocate when it has run out
     of room, and directly by anything that wants one. *)
  PROCEDURE Collect*;
  BEGIN
    IF collecting THEN RETURN END;
    collecting := TRUE;
    IF ~valgrindChecked THEN
      underValgrind := UnderValgrind() # 0; valgrindChecked := TRUE
    END;
    IF markStack = 0 THEN
      markStack := CAllocate(markStackCapacity, word)
    END;
    IF markStack # 0 THEN
      markStackCount := 0;
      markStackOverflowed := FALSE;
      MarkFromModuleTables;
      MarkPending(0);
      SpillRegisters;
      MarkFromStack;
      IF stackScanner # NIL THEN stackScanner END;
      FinishMarking;
      IF registeredCount > 0 THEN FindUnreachable END;
      Sweep;
      INC(collections)
    END;
    collecting := FALSE;
    RunPending
  END Collect;

  (* Adds chunks for target more bytes of block area: all of it in one
     chunk if it may, else, when the ceiling or calloc refuses that, what
     the ceiling leaves, in chunks of at most maxChunkBytes DIV 2, each
     refused one asked again at half its size, down to a default chunk
     (PLAN.md, "Ongoing implementation enhancements", 16, part 0). Until
     2026-12-01 a refused chunk was followed by one default chunk only,
     so a program near the ceiling crept up to it a default chunk per
     collection: podoc's 45 MB test ran 1218 collections in 606 s, where
     growing to the ceiling takes 27 in 8 s. *)
  PROCEDURE GrowBy(target: SYSTEM.ADDRESS);
    VAR piece, room, ask: SYSTEM.ADDRESS;
  BEGIN
    IF ~AddChunk(target) THEN
      piece := maxChunkBytes DIV 2;
      LOOP
        (* the block area of the biggest chunk the ceiling leaves room for *)
        room := ((heapLimit - totalChunkBytes - chunkHeaderBytes - chunkSlack) DIV (granule + 1)) * granule;
        ask := target;
        IF ask > piece THEN ask := piece END;
        IF ask > room THEN ask := room END;
        IF ask <= 0 THEN EXIT
        ELSIF AddChunk(ask) THEN target := target - ask
        ELSIF ask DIV 2 >= chunkBytes THEN piece := ask DIV 2
        ELSE EXIT
        END
      END
    END
  END GrowBy;

  (* After a collection: if the block area is smaller than growthPercent
     per cent of the live data (twice it by default), enough chunks to
     make it so, or as near it as the ceiling and calloc allow (GrowBy).
     Nothing if every chunk is refused: the collection may still have
     freed enough. *)
  PROCEDURE GrowAfterCollection;
    VAR target: SYSTEM.ADDRESS;
  BEGIN
    (* the live data times growthPercent DIV 100, or the ceiling if
       that is more, without overflow on a 32-bit machine: below the
       ceiling the product is under heapLimit - growthPercent, and the
       remainder's part under growthPercent *)
    IF liveBytesAtLastCollection DIV 100 >= heapLimit DIV growthPercent THEN
      target := heapLimit
    ELSE
      target := liveBytesAtLastCollection DIV 100 * growthPercent
        + liveBytesAtLastCollection MOD 100 * growthPercent DIV 100
    END;
    IF target > blockAreaBytes THEN GrowBy(target - blockAreaBytes) END
  END GrowAfterCollection;

  (* A collection, a larger heap if it is wanted, and a block of need
     bytes, 0 if there is still no room - or if this is the last of
     futileInARow futile collections in a row: ones after which the heap
     did not grow and less than futileFreePercent per cent of the block
     area is free (SetFutileCollectionLimit), so that a program at its
     ceiling ends instead of collecting for every few bytes it gets. *)
  PROCEDURE CollectAndTake(need: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
    VAR block, areaBefore: SYSTEM.ADDRESS; collectionsBefore: LONGINT;
  BEGIN
    (* with no chunk at all there is nothing to collect *)
    IF chunkHead # 0 THEN
      collectionsBefore := collections;
      Collect;
      areaBefore := blockAreaBytes;
      GrowAfterCollection;
      IF (collections # collectionsBefore) & (futileFreePercent > 0) THEN
        (* blockAreaBytes DIV 100 first: times 100 could overflow 32 bits *)
        IF (blockAreaBytes = areaBefore)
            & (blockAreaBytes - liveBytesAtLastCollection < blockAreaBytes DIV 100 * futileFreePercent) THEN
          INC(futileCount);
          IF futileCount >= futileInARow THEN futileCount := 0; RETURN 0 END
        ELSE
          futileCount := 0
        END
      END
    END;
    block := TakeBlock(need);
    IF (block = 0) & AddChunk(need) THEN block := TakeBlock(need) END;
    RETURN block
  END CollectAndTake;

  (* Allocate's work: dataSize bytes of zeroed memory whose tag word (at
     the returned address - one word) is tag - 0, or the address of a type
     descriptor. caller is where the NEW's call of Allocate returns to, for
     the trap's message: Allocate itself is GarbageCollectedHeap.c's, which
     can read it. Never 0: when there is no room, the hooks are called, and
     when none makes room, the program traps 11. *)
  PROCEDURE AllocateFrom(dataSize, tag, caller: SYSTEM.ADDRESS): SYSTEM.ADDRESS;
    VAR need, block, cursor, end, asked: SYSTEM.ADDRESS; i: LONGINT; madeRoom: BOOLEAN;
  BEGIN
    IF inHook THEN OutOfMemory(caller, 1) END;
    IF (dataSize < 0) OR (dataSize > maxObjectSize) THEN OutOfMemory(caller, 0) END;
    asked := dataSize;
    (* an empty object takes a byte, so that its data address lies inside
       its own block: with 8-byte words and no data it would be the next
       block's start, or the bump, and marking would miss this block (bug
       28; doc/developer/collector-empty-records.md). Here, not in
       BlockBytesFor, which sweeping calls for every block. *)
    IF dataSize = 0 THEN dataSize := 1 END;
    need := BlockBytesFor(dataSize);
    block := TakeBlock(need);
    IF block = 0 THEN block := CollectAndTake(need) END;
    (* the hooks, newest first, each once; a hook may remove itself or
       others, so i is checked against hookCount each time *)
    i := hookCount;
    WHILE (block = 0) & (i > 0) DO
      DEC(i);
      IF i < hookCount THEN
        inHook := TRUE;
        madeRoom := hooks[i](asked);
        inHook := FALSE;
        IF madeRoom THEN block := CollectAndTake(need) END
      ELSE
        i := hookCount
      END
    END;
    IF block = 0 THEN OutOfMemory(caller, 0) END;
    PutWord(block, dataSize * sizeUnit + inUseFlag);
    PutWord(block + word, tag);
    cursor := block + 2 * word;
    end := block + need;
    WHILE end - cursor > 0 DO
      PutWord(cursor, 0);
      cursor := cursor + word
    END;
    RETURN block + 2 * word
  END AllocateFrom;

  (* GarbageCollectedHeap.Allocate(dataSize, tag), what every NEW and
     SYSTEM.NEW calls, is in GarbageCollectedHeap.c, which reads its own
     return address and calls AllocateFrom. A module can call it as a NEW
     does, with the size of the data and the type's tag: it returns the
     data's address, or traps 11 as a NEW does. *)
  PROCEDURE ["C", "GarbageCollectedHeap.Allocate"] Allocate*(dataSize, tag: SYSTEM.ADDRESS): SYSTEM.ADDRESS;

  (* Adds hook to those Allocate calls when it finds no memory for a NEW,
     after its last collection: the newest added first, each at most once
     for that NEW, passed the data bytes asked for. A hook that answers
     TRUE has made room - freed a cache and dropped its pointers to it, or
     raised the limit with SetHeapLimit - and Allocate collects and tries
     again; when every hook has answered FALSE, or there are none, the
     program traps 11. A hook may also end the program itself, with its own
     message. A hook must not allocate: a NEW while a hook runs traps 11 at
     once. Adding a hook already added, or NIL, does nothing. The table
     holds 16 hooks; adding a 17th traps 21. *)
  PROCEDURE AddOutOfMemoryHook*(hook: OutOfMemoryHook);
    VAR i: LONGINT;
  BEGIN
    IF hook # NIL THEN
      i := 0;
      WHILE (i < hookCount) & (hooks[i] # hook) DO INC(i) END;
      IF i = hookCount THEN
        IF hookCount = hookTableSize THEN HookTableFull END;
        hooks[hookCount] := hook;
        INC(hookCount)
      END
    END
  END AddOutOfMemoryHook;

  (* Removes hook from those Allocate calls; nothing if it is not there. *)
  PROCEDURE RemoveOutOfMemoryHook*(hook: OutOfMemoryHook);
    VAR i: LONGINT;
  BEGIN
    i := 0;
    WHILE (i < hookCount) & (hooks[i] # hook) DO INC(i) END;
    IF i < hookCount THEN
      WHILE i < hookCount - 1 DO hooks[i] := hooks[i + 1]; INC(i) END;
      DEC(hookCount);
      hooks[hookCount] := NIL
    END
  END RemoveOutOfMemoryHook;

  (* The base of the machine stack, as the program's `main` sees it. *)
  PROCEDURE SetStackBase*(base: SYSTEM.ADDRESS);
  BEGIN
    stackBase := base
  END SetStackBase;

  (* The base SetStackBase recorded last. *)
  PROCEDURE StackBase*(): SYSTEM.ADDRESS;
  BEGIN
    RETURN stackBase
  END StackBase;

  (* For Coroutines (doc/developer/coroutines.md, decision 5): marks what
     every word from low up to high might point to, as the scan of the
     machine stack does. Only during a collection, from the procedure
     SetStackScanner installed. *)
  PROCEDURE MarkRange*(low, high: SYSTEM.ADDRESS);
  BEGIN
    low := low - low MOD word;
    IF underValgrind THEN MarkRangeDefined(low, high); RETURN END;
    WHILE high - low >= word DO
      MarkCandidate(GetWord(low));
      low := low + word
    END
  END MarkRange;

  (* For Coroutines: scanner is called by every collection after the
     machine stack has been scanned, to scan the stacks of the suspended
     coroutines with MarkRange. NIL removes it. *)
  PROCEDURE SetStackScanner*(scanner: StackScanner);
  BEGIN
    stackScanner := scanner
  END SetStackScanner;

  (* For Coroutines: whether a finalizer is running, in which a Transfer
     traps (decision 7). *)
  PROCEDURE RunningFinalizer*(): BOOLEAN;
  BEGIN
    RETURN finalizersRunning > 0
  END RunningFinalizer;

  (* The most bytes the heap may ask calloc for in total. A limit already
     below what is held is accepted; the heap just cannot grow.
     POC_HEAP_LIMIT, read when the program starts, wins over this call
     (SETTINGS FROM THE ENVIRONMENT below). *)
  PROCEDURE SetHeapLimit*(bytes: SYSTEM.ADDRESS);
  BEGIN
    IF ~(limitSetting IN fromEnvironment) THEN heapLimit := bytes END
  END SetHeapLimit;

  (* The size the heap grows by (a bigger request gets a chunk of its
     own size). Takes effect for the next chunk.
     POC_HEAP_CHUNK, read when the program starts, wins over this call
     (SETTINGS FROM THE ENVIRONMENT below). *)
  PROCEDURE SetChunkSize*(bytes: SYSTEM.ADDRESS);
  BEGIN
    IF (bytes >= 1024) & (bytes <= maxChunkBytes) & ~(chunkSetting IN fromEnvironment) THEN
      chunkBytes := bytes
    END
  END SetChunkSize;

  (* How much room a collection leaves: after one, the heap grows until
     the block area is percent per cent of the live data, if it is
     smaller. The default is 200, twice the live data; a smaller factor
     holds less memory and collects more often (at 150 a collection
     leaves room for half the live data, at 200 for all of it, so
     collections come twice as often). Values outside 125..1000 leave the
     setting as it was. Takes effect at the next collection. (PLAN.md,
     "Ongoing implementation enhancements", 28.)
     POC_HEAP_GROWTH, read when the program starts, wins over this call
     (SETTINGS FROM THE ENVIRONMENT below). *)
  PROCEDURE SetGrowthFactor*(percent: LONGINT);
  BEGIN
    IF (percent >= 125) & (percent <= 1000) & ~(growthSetting IN fromEnvironment) THEN
      growthPercent := SYSTEM.VAL(SYSTEM.ADDRESS, percent)
    END
  END SetGrowthFactor;

  (* When Allocate gives up on a heap at its ceiling: after inARow
     collections in a row that it started, each leaving less than
     freePercent per cent of the block area free with the heap unable to
     grow, the NEW goes to the out-of-memory hooks and then traps 11, even
     if the last collection freed enough for it. With freePercent free a
     collection traces about (100 - freePercent) / freePercent bytes for
     every byte the program gets. The default is 2 and 5; freePercent 0
     turns the rule off, and values outside 0..99, or an inARow below 1,
     leave the setting as it was. A Collect the program calls is never
     counted. (PLAN.md, "Ongoing implementation enhancements", 16.)
     POC_HEAP_FUTILE, read when the program starts, wins over this call
     (SETTINGS FROM THE ENVIRONMENT below). *)
  PROCEDURE SetFutileCollectionLimit*(freePercent, inARow: LONGINT);
  BEGIN
    IF (freePercent >= 0) & (freePercent <= 99) & (inARow >= 1)
        & ~(futileSetting IN fromEnvironment) THEN
      futileFreePercent := freePercent;
      futileInARow := inARow;
      futileCount := 0
    END
  END SetFutileCollectionLimit;

  (* How many entries the mark stack holds, for good: it does not grow
     then, as the default one does when it is full. A tiny one exercises
     the overflow fallback. Only effective before the first collection.
     POC_HEAP_MARK_STACK, read when the program starts, wins over this call
     (SETTINGS FROM THE ENVIRONMENT below). *)
  PROCEDURE SetMarkStackCapacity*(entries: SYSTEM.ADDRESS);
  BEGIN
    IF (entries >= 1) & (markStack = 0) & ~(markStackSetting IN fromEnvironment) THEN
      markStackCapacity := entries; markStackFixed := TRUE
    END
  END SetMarkStackCapacity;

  (* ---- settings from the environment ---- *)

  (* SETTINGS FROM THE ENVIRONMENT. The module body reads five environment
     variables, and a setting one of them gives wins over the program's
     own: the setter for it then changes nothing. (PLAN.md, "Ongoing
     implementation enhancements", 29.)

       POC_HEAP_LIMIT       SetHeapLimit's bytes, 1 or more
       POC_HEAP_CHUNK       SetChunkSize's bytes, 1K..256M
       POC_HEAP_GROWTH      SetGrowthFactor's percent, 125..1000
       POC_HEAP_FUTILE      SetFutileCollectionLimit's freePercent and
                            inARow, as "2,5": 0..99, then 1 or more
       POC_HEAP_MARK_STACK  SetMarkStackCapacity's entries, 1 or more

     A size is decimal digits, then K, M or G for that many KiB, MiB or
     GiB if any (either case). A value that is not of its form or not in
     its range is ignored, with a line on standard error that names it:
     POC_HEAP_GROWTH="50" ignored: not 125..1000. *)

  (* The value of the environment variable name, in settingText; FALSE
     if there is none. *)
  PROCEDURE ReadSetting(name: ARRAY OF CHAR): BOOLEAN;
    VAR value: SYSTEM.ADDRESS; i: LONGINT; ch: CHAR;
  BEGIN
    value := CGetEnv(SYSTEM.ADR(name));
    IF value = 0 THEN RETURN FALSE END;
    i := 0;
    SYSTEM.GET(value, ch);
    WHILE (ch # 0X) & (i < LEN(settingText) - 1) DO
      settingText[i] := ch;
      INC(i);
      SYSTEM.GET(value + i, ch)
    END;
    settingText[i] := 0X;
    settingTooLong := ch # 0X;
    RETURN TRUE
  END ReadSetting;

  (* message, a line on standard error *)
  PROCEDURE WriteMessage;
  BEGIN
    message[messageLength] := 0AX;
    SysWrite(2, SYSTEM.ADR(message), messageLength + 1)
  END WriteMessage;

  (* The decimal number at scanPosition, at most max, in value, scanned
     past; FALSE if there is no digit there or it is too big. *)
  PROCEDURE ScanNumber(max: SYSTEM.ADDRESS; VAR value: SYSTEM.ADDRESS): BOOLEAN;
    VAR digit: SYSTEM.ADDRESS; any: BOOLEAN;
  BEGIN
    value := 0;
    any := FALSE;
    IF settingTooLong THEN RETURN FALSE END;
    WHILE (settingText[scanPosition] >= "0") & (settingText[scanPosition] <= "9") DO
      digit := ORD(settingText[scanPosition]) - ORD("0");
      IF value > (max - digit) DIV 10 THEN RETURN FALSE END;
      value := value * 10 + digit;
      INC(scanPosition);
      any := TRUE
    END;
    RETURN any
  END ScanNumber;

  (* The whole value a number at most max, in value. *)
  PROCEDURE ScanWhole(max: SYSTEM.ADDRESS; VAR value: SYSTEM.ADDRESS): BOOLEAN;
  BEGIN
    scanPosition := 0;
    RETURN ScanNumber(max, value) & (settingText[scanPosition] = 0X)
  END ScanWhole;

  (* The whole value a size, in bytes. *)
  PROCEDURE ScanSize(VAR bytes: SYSTEM.ADDRESS): BOOLEAN;
    VAR unit: SYSTEM.ADDRESS; ch: CHAR;
  BEGIN
    scanPosition := 0;
    IF ~ScanNumber(maxAddress, bytes) THEN RETURN FALSE END;
    ch := settingText[scanPosition];
    unit := 1;
    IF (ch = "K") OR (ch = "k") THEN unit := 1024
    ELSIF (ch = "M") OR (ch = "m") THEN unit := 1048576
    ELSIF (ch = "G") OR (ch = "g") THEN unit := 1073741824
    END;
    IF unit > 1 THEN
      IF bytes > maxAddress DIV unit THEN RETURN FALSE END;
      bytes := bytes * unit;
      INC(scanPosition)
    END;
    RETURN settingText[scanPosition] = 0X
  END ScanSize;

  (* text added to message, as much as fits *)
  PROCEDURE AppendToMessage(text: ARRAY OF CHAR);
    VAR i: LONGINT;
  BEGIN
    i := 0;
    WHILE (i < LEN(text)) & (text[i] # 0X) & (messageLength < LEN(message) - 1) DO
      message[messageLength] := text[i];
      INC(messageLength);
      INC(i)
    END;
    message[messageLength] := 0X
  END AppendToMessage;

  (* The line that says name's value is ignored, and why: the value's
     first 64 characters, then "..." if there are more. *)
  PROCEDURE Warn(name, reason: ARRAY OF CHAR);
    VAR shown: ARRAY 68 OF CHAR; i: LONGINT;
  BEGIN
    i := 0;
    WHILE (i < 64) & (settingText[i] # 0X) DO shown[i] := settingText[i]; INC(i) END;
    shown[i] := 0X;
    IF (settingText[i] # 0X) OR settingTooLong THEN
      shown[i] := "."; shown[i + 1] := "."; shown[i + 2] := "."; shown[i + 3] := 0X
    END;
    messageLength := 0;
    AppendToMessage(name);
    AppendToMessage('="');
    AppendToMessage(shown);
    AppendToMessage('" ignored: ');
    AppendToMessage(reason);
    WriteMessage
  END Warn;

  (* The settings the names give (SETTINGS FROM THE ENVIRONMENT above),
     over the defaults, from the module body. *)
  PROCEDURE ReadEnvironment;
    VAR value, inARow: SYSTEM.ADDRESS;
  BEGIN
    IF ReadSetting("POC_HEAP_LIMIT") THEN
      IF ScanSize(value) & (value >= 1) THEN
        heapLimit := value;
        INCL(fromEnvironment, limitSetting)
      ELSE Warn("POC_HEAP_LIMIT", "not a size of 1 byte or more")
      END
    END;
    IF ReadSetting("POC_HEAP_CHUNK") THEN
      IF ScanSize(value) & (value >= 1024) & (value <= maxChunkBytes) THEN
        chunkBytes := value;
        INCL(fromEnvironment, chunkSetting)
      ELSE Warn("POC_HEAP_CHUNK", "not a size of 1K..256M")
      END
    END;
    IF ReadSetting("POC_HEAP_GROWTH") THEN
      IF ScanWhole(1000, value) & (value >= 125) THEN
        growthPercent := value;
        INCL(fromEnvironment, growthSetting)
      ELSE Warn("POC_HEAP_GROWTH", "not 125..1000")
      END
    END;
    IF ReadSetting("POC_HEAP_FUTILE") THEN
      scanPosition := 0;
      IF ScanNumber(99, value) & (settingText[scanPosition] = ",") THEN
        INC(scanPosition);
        IF ScanNumber(maxInARow, inARow) & (settingText[scanPosition] = 0X)
            & (inARow >= 1) THEN
          futileFreePercent := SYSTEM.VAL(LONGINT, value);
          futileInARow := SYSTEM.VAL(LONGINT, inARow);
          futileCount := 0;
          INCL(fromEnvironment, futileSetting)
        END
      END;
      IF ~(futileSetting IN fromEnvironment) THEN
        Warn("POC_HEAP_FUTILE", "not 0..99, a comma, then 1 or more")
      END
    END;
    IF ReadSetting("POC_HEAP_MARK_STACK") THEN
      IF ScanWhole(maxAddress DIV 64, value) & (value >= 1) THEN
        markStackCapacity := value; markStackFixed := TRUE;
        INCL(fromEnvironment, markStackSetting)
      ELSE Warn("POC_HEAP_MARK_STACK", "not 1 entry or more")
      END
    END
  END ReadEnvironment;

  (* ---- observation, for tests and tools ---- *)

  (* The number of collections so far. *)
  PROCEDURE CollectionCount*(): LONGINT;
  BEGIN
    RETURN collections
  END CollectionCount;

  (* Bytes obtained from calloc so far. *)
  PROCEDURE HeapBytes*(): SYSTEM.ADDRESS;
  BEGIN
    RETURN totalChunkBytes
  END HeapBytes;

  (* Bytes in allocated blocks - headers and rounding included - the last
     collection found reachable. *)
  PROCEDURE LiveBytes*(): SYSTEM.ADDRESS;
  BEGIN
    RETURN liveBytesAtLastCollection
  END LiveBytes;

  (* TRUE if address lies anywhere inside a block that is allocated now. *)
  PROCEDURE IsAllocated*(address: SYSTEM.ADDRESS): BOOLEAN;
    VAR chunk, block: SYSTEM.ADDRESS;
  BEGIN
    chunk := ChunkOf(address);
    IF chunk = 0 THEN RETURN FALSE END;
    block := FindBlock(chunk, address);
    IF block = 0 THEN RETURN FALSE END;
    RETURN IsInUse(GetWord(block))
  END IsAllocated;

  (* The tag word of obj, an object on this heap: NIL, or its type
     descriptor, the same for every record of one type. *)
  PROCEDURE TagOf*(obj: SYSTEM.PTR): SYSTEM.PTR;
  BEGIN
    RETURN SYSTEM.VAL(SYSTEM.PTR, GetWord(SYSTEM.VAL(SYSTEM.ADDRESS, obj) - word))
  END TagOf;

  (* A collection, then visit called with each block still allocated, in
     address order: its tag word (as TagOf), the object's data size and
     the whole block's size in bytes (the data size of an object with no
     data is 1, as Allocate pads it). visit must not allocate. For
     measuring what holds a program's memory (doc/developer/vms-memory.md,
     step 1). *)
  PROCEDURE Census*(visit: CensusVisitor);
    VAR chunk, block, end, header: SYSTEM.ADDRESS;
  BEGIN
    Collect;
    chunk := chunkHead;
    WHILE chunk # 0 DO
      block := ChunkField(chunk, chunkFirstBlock);
      end := ChunkField(chunk, chunkBump);
      WHILE end - block > 0 DO
        header := GetWord(block);
        IF IsInUse(header) THEN
          visit(SYSTEM.VAL(SYSTEM.PTR, GetWord(block + word)),
            SYSTEM.VAL(LONGINT, header DIV sizeUnit),
            SYSTEM.VAL(LONGINT, BlockBytesOf(header)))
        END;
        block := block + BlockBytesOf(header)
      END;
      chunk := ChunkField(chunk, chunkNext)
    END
  END Census;

  (* ---- finalization, the public interface ---- *)

  (* Finalizes every object pending or still registered, newest first,
     reachable or not, and those their finalizers register in turn: voc's
     Heap.FINALL. *)
  PROCEDURE FinalizeAll*;
  BEGIN
    WHILE (pendingCount > 0) OR (registeredCount > 0) DO
      IF pendingCount > 0 THEN FinalizeLast(pending, pendingCount)
      ELSE FinalizeLast(registered, registeredCount)
      END
    END
  END FinalizeAll;

  (* atexit's handler: FinalizeAll, with the stack scanned from here.
     After main has returned its frame, where the scan stops, is gone and
     this one is above it; after a trap the frames above this one never
     run again. *)
  PROCEDURE FinalizeAtExit;
    VAR marker: SYSTEM.ADDRESS;
  BEGIN
    stackBase := SYSTEM.ADR(marker) + word;
    FinalizeAll
  END FinalizeAtExit;

  (* Has finalize called with obj when obj can no longer be reached, or
     when the program ends (FINALIZATION above). Nothing if obj is not an
     object on this heap, finalize is NIL, or calloc refuses the table
     room. *)
  PROCEDURE RegisterFinalizer*(obj: SYSTEM.PTR; finalize: Finalizer);
    VAR object: SYSTEM.ADDRESS; status: SYSTEM.INT32;
  BEGIN
    object := SYSTEM.VAL(SYSTEM.ADDRESS, obj);
    IF (finalize # NIL) & IsAllocated(object)
        & RoomForEntry(registered, registeredCount, registeredCapacity) THEN
      PutWord(registered + 2 * registeredCount * word, object);
      SYSTEM.PUT(registered + (2 * registeredCount + 1) * word, finalize);
      INC(registeredCount);
      IF ~exitHandlerSet THEN
        exitHandlerSet := TRUE;
        status := AtExit(FinalizeAtExit)
      END
    END
  END RegisterFinalizer;

BEGIN
  word := SIZE(SYSTEM.ADDRESS);
  (* MIN(SYSTEM.ADDRESS): the top bit alone, reached by doubling (the last
     doubling wraps), so that a poc released before bug 27's fix, which
     refused MAX/MIN of SYSTEM.ADDRESS, still compiles this module *)
  orderBias := 1;
  WHILE orderBias > 0 DO orderBias := orderBias * 2 END;
  heapLimit := defaultHeapLimit;
  chunkBytes := defaultChunkBytes;
  markStackCapacity := defaultMarkStackEntries;
  futileFreePercent := defaultFutileFreePercent;
  futileInARow := defaultFutileInARow;
  growthPercent := defaultGrowthPercent;
  maxAddress := -(orderBias + 1);
  ReadEnvironment
END GarbageCollectedHeap.
