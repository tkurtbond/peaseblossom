MODULE StrictWide;
  (* Uses an extension the checker finds; imported by a module compiled
     with -strict, it is not held to the report. *)
  VAR count*: HUGEINT;
END StrictWide.
