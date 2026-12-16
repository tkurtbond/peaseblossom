/* Directories.c - the part of Directories.Mod written in C (PLAN.md
   Phase 16 step 4), compiled by clang for the target from the system's
   own headers, as Platform.c is: S_ISDIR is a macro of them, and mkdir's
   mode_t is 16 bits on FreeBSD, 32 elsewhere. The names contain "-", as
   Platform.c's do. realpath is given a buffer of PATH_MAX, which every
   one of the four systems takes (library item 9 step 3). The listing
   (step 4) is opendir, readdir and closedir, an entry's kind from its
   d_type, which Linux and the three BSDs have, or from fstatat when the
   file system leaves it DT_UNKNOWN. */

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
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

/* The directory name opened for a listing: its DIR, or 0 if it cannot be
   opened (it is not there, not a directory, or not readable). */
void *DirectoriesOpenListing(const char *name) NAME("open-listing");
void *DirectoriesOpenListing(const char *name)
{
  return opendir(name);
}

/* Directories.Mod's kinds of entry: regular, directory, link, other. */
enum { kindRegular, kindDirectory, kindLink, kindOther };

static int32_t KindOfMode(mode_t mode)
{
  if (S_ISREG(mode)) return kindRegular;
  if (S_ISDIR(mode)) return kindDirectory;
  if (S_ISLNK(mode)) return kindLink;
  return kindOther;
}

/* The directory's next entry but "." and "..", its name in name, which
   holds size bytes, and its kind in *kind, a symbolic link not followed:
   1, or 0 at the end, -1 if reading failed, -2 if the name does not fit
   (the entry is passed over). */
int32_t DirectoriesNextEntry(void *dir, char *name, intptr_t size, int32_t *kind)
  NAME("next-entry");
int32_t DirectoriesNextEntry(void *dir, char *name, intptr_t size, int32_t *kind)
{
  struct dirent *entry;
  struct stat s;
  size_t length;
  for (;;) {
    errno = 0;
    entry = readdir((DIR *)dir);
    if (entry == NULL) return errno == 0 ? 0 : -1;
    if (entry->d_name[0] == '.'
        && (entry->d_name[1] == 0
            || (entry->d_name[1] == '.' && entry->d_name[2] == 0)))
      continue;
    length = strlen(entry->d_name);
    if ((intptr_t)length >= size) return -2;
    memcpy(name, entry->d_name, length + 1);
    switch (entry->d_type) {
    case DT_REG: *kind = kindRegular; break;
    case DT_DIR: *kind = kindDirectory; break;
    case DT_LNK: *kind = kindLink; break;
    case DT_UNKNOWN:
      if (fstatat(dirfd((DIR *)dir), entry->d_name, &s, AT_SYMLINK_NOFOLLOW) == 0)
        *kind = KindOfMode(s.st_mode);
      else
        *kind = kindOther;
      break;
    default: *kind = kindOther;
    }
    return 1;
  }
}

/* The listing's directory closed. */
void DirectoriesCloseListing(void *dir) NAME("close-listing");
void DirectoriesCloseListing(void *dir)
{
  closedir((DIR *)dir);
}
