/* GarbageCollectedHeap's part in C: the stack scan's words, as memcheck
   should see them (doc/developer/collector-under-valgrind.md).

   The collector scans a stack conservatively: every word between the
   stack pointer and the stack's base that holds a heap block's address
   keeps that block. memcheck takes a word of a frame for undefined until
   the program writes it, and LLVM reserves slots that a function writes
   only on some paths, so such a slot can still hold a pointer an earlier
   call left there. When that pointer names a live block, the collector's
   tests of the word, and the marking of the block it reaches, use an
   undefined value, and memcheck reports each use, thousands of times in a
   long run, though the scan is right: a stale word keeps at most a block
   no longer needed, as with any conservative collector.

   So under valgrind the scan reads each word through DefinedWord, which
   copies the word and tells memcheck that the copy, not the stack, is
   defined. What memcheck knows of the stack is unchanged, so a real use
   of an undefined value anywhere else is still reported. Run natively,
   the collector asks UnderValgrind once and reads the words itself; on
   OpenBSD and NetBSD, where valgrind does not run, valgrind.h makes
   RUNNING_ON_VALGRIND 0 alone.

   And the traps the heap raises itself (PLAN.md, "Ongoing implementation
   enhancements", 15): OutOfMemory, trap 11, when Allocate finds no
   memory (Allocate itself is here, to read its return address), and trap 21 when AddOutOfMemoryHook finds its table full. They
   are here, not in the Oberon module, so that the compiler cannot inline
   OutOfMemory into Allocate: `break GarbageCollectedHeap.OutOfMemory` in
   gdb or lldb stops a program built with -g at the failing NEW, with the
   backtrace. The message names the NEW's place as the return address
   Allocate was given, relative to the object holding it, the form
   `addr2line -f -e <object> <offset>` takes. dl_iterate_phdr finds the
   object: in the C library on Linux and the three BSDs alike, where
   dladdr needs libdl on a glibc before 2.34. Nothing here allocates. */
#ifdef __linux__
#define _GNU_SOURCE
#endif
#include <errno.h>
#include <link.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include "valgrind.h"
#include "memcheck.h"

#define NAME(n) __asm__("GarbageCollectedHeap.-" n)

/* Whether the program runs under valgrind: 1 if so, else 0. */
int32_t GarbageCollectedHeapUnderValgrind(void) NAME("under-valgrind");
int32_t GarbageCollectedHeapUnderValgrind(void)
{
  return RUNNING_ON_VALGRIND != 0;
}

/* The word at address, as a value memcheck takes for defined. */
uintptr_t GarbageCollectedHeapDefinedWord(uintptr_t address) NAME("defined-word");
uintptr_t GarbageCollectedHeapDefinedWord(uintptr_t address)
{
  volatile uintptr_t word = *(volatile uintptr_t *)address;
  (void)VALGRIND_MAKE_MEM_DEFINED(&word, sizeof word);
  return word;
}

/* The object holding an address, for the trap's message. */
struct object_search {
  uintptr_t address;
  uintptr_t bias;   /* what the object's addresses were moved by: 0 for a
                       program that is not position-independent */
  const char *name; /* "" for the program itself */
  int found;
};

static int search_object(struct dl_phdr_info *info, size_t size, void *data)
{
  struct object_search *search = data;
  int i;
  (void)size;
  for (i = 0; i < info->dlpi_phnum; i++) {
    uintptr_t start;
    if (info->dlpi_phdr[i].p_type != PT_LOAD) continue;
    start = info->dlpi_addr + info->dlpi_phdr[i].p_vaddr;
    if (search->address - start < info->dlpi_phdr[i].p_memsz) {
      search->bias = info->dlpi_addr;
      search->name = info->dlpi_name != NULL ? info->dlpi_name : "";
      search->found = 1;
      return 1;
    }
  }
  return 0;
}

static void write_text(const char *text)
{
  size_t length = strlen(text);
  while (length > 0) {
    ssize_t written = write(2, text, length);
    if (written < 0) {
      if (errno == EINTR) continue;
      return;
    }
    text += written;
    length -= (size_t)written;
  }
}

static void write_hex(uintptr_t value)
{
  char digits[2 + 2 * sizeof value + 1];
  char *p = digits + sizeof digits - 1;
  *p = '\0';
  do {
    *--p = "0123456789abcdef"[value & 15];
    value >>= 4;
  } while (value != 0);
  *--p = 'x';
  *--p = '0';
  write_text(p);
}

static const char *program_name(void)
{
#if defined(__GLIBC__)
  return program_invocation_short_name;
#else
  return getprogname();
#endif
}

/* Trap 11: Allocate found no memory for a NEW whose call returns to
   caller (0 if unknown). inHook is nonzero when the NEW came from an
   out-of-memory hook, which must not allocate. Ends the program by exit,
   so that the finalizers run (atexit), as after every trap. */
void GarbageCollectedHeapOutOfMemory(uintptr_t caller, int32_t inHook)
  __asm__("GarbageCollectedHeap.OutOfMemory");
void GarbageCollectedHeapOutOfMemory(uintptr_t caller, int32_t inHook)
{
  struct object_search search;
  const char *name, *slash;
  write_text(inHook ? "heap exhausted: NEW in an out-of-memory hook"
                    : "heap exhausted: NEW cannot allocate the block");
  if (caller != 0) {
    /* the return address is just past the call: one byte back is inside it */
    search.address = caller - 1;
    search.found = 0;
    write_text(" (at ");
    if (dl_iterate_phdr(search_object, &search) != 0 && search.found) {
      name = search.name[0] != '\0' ? search.name : program_name();
      slash = strrchr(name, '/');
      write_text(slash != NULL ? slash + 1 : name);
      write_text("+");
      write_hex(caller - 1 - search.bias);
    } else {
      write_hex(caller - 1);
    }
    write_text(")");
  }
  write_text("\n");
  exit(11);
}

/* Allocate, which every NEW and SYSTEM.NEW calls: the Oberon module's
   AllocateFrom, told where this call returns to, the NEW's place for
   OutOfMemory's message. Never inlined, -lto included, so that the
   address is the NEW's. */
intptr_t GarbageCollectedHeapAllocateFrom(intptr_t dataSize, intptr_t tag, uintptr_t caller)
  __asm__("GarbageCollectedHeap.AllocateFrom");
intptr_t GarbageCollectedHeapAllocate(intptr_t dataSize, intptr_t tag)
  __asm__("GarbageCollectedHeap.Allocate") __attribute__((noinline));
intptr_t GarbageCollectedHeapAllocate(intptr_t dataSize, intptr_t tag)
{
  return GarbageCollectedHeapAllocateFrom(dataSize, tag,
                                          (uintptr_t)__builtin_return_address(0));
}

/* Trap 21: AddOutOfMemoryHook found its table full. */
void GarbageCollectedHeapHookTableFull(void) NAME("hook-table-full");
void GarbageCollectedHeapHookTableFull(void)
{
  write_text("AddOutOfMemoryHook: the table of hooks is full\n");
  exit(21);
}
