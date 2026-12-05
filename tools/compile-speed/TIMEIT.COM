$ ! Runs symbol CMD in this (spawned) process, then reports its CPU,
$ ! page faults, peak virtual memory and working set. P1 is a label.
$ SET NOON
$ C0 = F$GETJPI("","CPUTIM")
$ F0 = F$GETJPI("","PAGEFLTS")
$ E0 = F$TIME()
$ 'CMD'
$ S = $STATUS
$ C1 = F$GETJPI("","CPUTIM")
$ F1 = F$GETJPI("","PAGEFLTS")
$ E1 = F$TIME()
$ CPU = C1 - C0
$ FLT = F1 - F0
$ VP = F$GETJPI("","VIRTPEAK")
$ WP = F$GETJPI("","WSPEAK")
$ WRITE SYS$OUTPUT "RESULT ''P1' cpu=''CPU' flt=''FLT' vpeak=''VP' wspeak=''WP' start=''E0' end=''E1' status=''S'"
$ EXIT 1
