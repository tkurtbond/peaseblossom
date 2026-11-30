#!/bin/sh
. ../../testenv.sh
# Like llvm-index-range-trap: each program's stdout and stderr (the trap's
# own message) and exit status go into "result", because a trap is exactly
# an early exit with a marker on stderr. Every program prints "A", then
# must trap before it can print "B" - except heaphook, the one whose
# out-of-memory hook makes room when the heap is full. heapfull's trap
# names the NEW's place as an offset, which changes with the code: it is
# masked (by sed, which on OpenBSD would end the others' last lines).
POC_IMPORT_PATH=../../../rtl/llvm
export POC_IMPORT_PATH
: >result
for name in nilfield nilcaret nilchain nilindex nillocal guardfail withnomatch nilis nilguard nilwith nilmethod nilvarrecv nilvararg varguardfail varwithnomatch heapfull heaphook
do
  echo "== $name" >>result
  poc -o "$name.exe" -build "$name.mod" >/dev/null
  "./$name.exe" >output 2>&1
  status=$?
  case $name in
  heapfull) sed 's/(at \([^+]*\)+0x[0-9a-f]*)/(at \1+0x...)/' output >>result ;;
  *) cat output >>result ;;
  esac
  printf '\nexit=%d\n' "$status" >>result
done
rm -f output
. ../../testresult.sh
