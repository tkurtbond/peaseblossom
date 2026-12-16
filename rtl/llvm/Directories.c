/* Directories.c - the part of Directories.Mod written in C (PLAN.md
   Phase 16 step 4), compiled by clang for the target from the system's
   own headers, as Platform.c is: S_ISDIR is a macro of them, and mkdir's
   mode_t is 16 bits on FreeBSD, 32 elsewhere. The names contain "-", as
   Platform.c's do. realpath is given a buffer of PATH_MAX, which every
   one of the four systems takes (library item 9 step 3). */

#include <errno.h>
#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>

#define NAME(n) __asm__("Directories.-" n)

/* Whether name is a directory. */
int32_t DirectoriesIsDirectory(const char *name) NAME("is-directory");
int32_t DirectoriesIsDirectory(const char *name)
{
  struct stat s;
  return stat(name, &s) == 0 && S_ISDIR(s.st_mode);
}

/* Makes the directory name, readable, writable and searchable by all but
   what the umask takes away: 0 or the errno value. */
int32_t DirectoriesMake(const char *name) NAME("make");
int32_t DirectoriesMake(const char *name)
{
  return mkdir(name, 0777) < 0 ? errno : 0;
}

/* The name of the file name names with every symbolic link, "." and ".."
   resolved, as realpath gives it, in result, which holds size bytes: its
   length, -1 if realpath cannot resolve name (it is not there, for one),
   -2 if result is too small. */
int32_t DirectoriesRealPath(const char *name, char *result, intptr_t size)
  NAME("real-path");
int32_t DirectoriesRealPath(const char *name, char *result, intptr_t size)
{
  char resolved[PATH_MAX];
  size_t length;
  if (realpath(name, resolved) == NULL) return -1;
  length = strlen(resolved);
  if ((intptr_t)length >= size) return -2;
  memcpy(result, resolved, length + 1);
  return (int32_t)length;
}
