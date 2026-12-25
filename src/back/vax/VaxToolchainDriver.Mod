MODULE VaxToolchainDriver;

  (* The VAX/VMS target's driver (PLAN.md Phases 15 and 16; doc/developer/
     vax-macro32-backend.md, sections 10, 12 and 13). It writes a module's
     MACRO-32, VaxCodeGenerator's, to <outputDir>/<Module>.mar, and
     deleted again if the generator met what it cannot lower yet, as
     LLVMToolchainDriver.EmitIR does for IR. Assembling and linking are
     done on VMS: for -build and -compile poc writes a DCL build procedure
     beside the .mar files (WriteBuildProcedure, decided with the user
     2026-10-09) and runs nothing there itself, and for -library a
     library's (WriteLibraryProcedures, Phase 17). The target is named by
     the triple "vax-dec-vms" (decided with the user 2026-10-06): -target vax-dec-vms
     selects it, and -emit-macro32 implies it. *)

  IMPORT Files, Platform, Directories, FileNames, Diagnostics, SyntaxTree, SymbolTable, VaxCodeGenerator, VaxInstructions,
    VaxImage, VaxEncoder, ObjectRecords, VaxObjectWriter;

  CONST
    triple* = "vax-dec-vms";
    (* the library rtl/vax and PocRtl.mar make, which every other library
       and program for the VAX links (section 18, proposal 4) *)
    runtimeLibrary* = "POCRTL";
    pathBufferLength* = 1400;
    (* the longest line of an options file a procedure can make: CREATE
       reads a data line of at most 512 characters (found on the
       development system, 2026-10-27), and LINK takes one that long *)
    optionLineLength* = 512;

  TYPE
    (* a module of a build procedure, in the order MACRO takes them *)
    Unit* = POINTER TO UnitDesc;
    UnitDesc* = RECORD
      name*: ARRAY 64 OF CHAR;
      next*: Unit
    END;

    (* a line of an options file, from poc -link (PLAN.md, "Ongoing
       implementation enhancements"), in the order given *)
    OptionLine* = POINTER TO OptionLineDesc;
    OptionLineDesc* = RECORD
      text*: ARRAY optionLineLength + 1 OF CHAR;
      next*: OptionLine
    END;

    (* a module encoded in this run, and the global symbols it defines, in
       the order it defines them (GlobalSymbols) *)
    Encoded = POINTER TO EncodedDesc;
    EncodedDesc = RECORD
      name: ARRAY 64 OF CHAR;
      symbols: Unit;
      next: Encoded
    END;

  VAR
    (* which of a module's files EmitModule writes: its MACRO-32
       (-emit-macro32, and a build with -vax-macro32), its encoded image
       (-emit-vax-image) and its object (-emit-vax-object, and a build with
       -vax-objects), any of them (PLAN.md Phase 18 step 6; doc/developer/
       vax-object-language.md, section 17, proposal 8) *)
    writeMacro*, writeImage*, writeObject*: BOOLEAN;
    (* whether the procedures poc writes for objects first convert each
       one that arrived as fixed-length records, as an object written on
       Linux or a BSD and sent to VMS in binary does (section 17, proposal
       3): poc's procedures on any host but VMS *)
    convertObjects*: BOOLEAN;
    (* whether they convert so the object files named on the command line
       (section 13.1), whichever way the modules go: poc's on any host but
       VMS *)
    convertNamedObjects*: BOOLEAN;
    (* whether an object has the debugger records (poc -g) *)
    debug*: BOOLEAN;
    (* the compiler, as an object's language processor header names it:
       "Peaseblossom poc <version>", which Poc.Mod sets *)
    processor*: ARRAY 64 OF CHAR;
    encoded: Encoded;

  PROCEDURE IsVaxTriple*(t: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN t = triple
  END IsVaxTriple;

  PROCEDURE Append(VAR s: ARRAY OF CHAR; t: ARRAY OF CHAR);
    VAR i, j: INTEGER;
  BEGIN
    i := 0;
    WHILE s[i] # 0X DO INC(i) END;
    j := 0;
    WHILE (t[j] # 0X) & (i < LEN(s) - 1) DO s[i] := t[j]; INC(i); INC(j) END;
    s[i] := 0X
  END Append;

  (* n, not negative, appended to s in decimal *)
  PROCEDURE AppendInt(VAR s: ARRAY OF CHAR; n: INTEGER);
    VAR reversed: ARRAY 8 OF CHAR; digits: ARRAY 8 OF CHAR; i, j: INTEGER;
  BEGIN
    i := 0;
    REPEAT reversed[i] := CHR(ORD("0") + n MOD 10); n := n DIV 10; INC(i) UNTIL n = 0;
    j := 0;
    WHILE i > 0 DO DEC(i); digits[j] := reversed[i]; INC(j) END;
    digits[j] := 0X;
    Append(s, digits)
  END AppendInt;

  PROCEDURE ModuleFilePath*(outputDir, moduleName: ARRAY OF CHAR; VAR path: ARRAY OF CHAR);
    VAR name: ARRAY 72 OF CHAR;
  BEGIN
    COPY(moduleName, name); Append(name, ".mar");
    IF ~Directories.MakePath(outputDir, name, path) THEN Diagnostics.CannotName(outputDir, name) END
  END ModuleFilePath;

  (* <outputDir>/<moduleName><extension> *)
  PROCEDURE ModuleFile(outputDir, moduleName, extension: ARRAY OF CHAR; VAR path: ARRAY OF CHAR);
    VAR name: ARRAY 72 OF CHAR;
  BEGIN
    COPY(moduleName, name); Append(name, extension);
    IF ~Directories.MakePath(outputDir, name, path) THEN Diagnostics.CannotName(outputDir, name) END
  END ModuleFile;

  (* The first of the module's files EmitModule writes, in the order .mar,
     .obj, .image, to name it once *)
  PROCEDURE ModuleOutputPath*(outputDir, moduleName: ARRAY OF CHAR; VAR path: ARRAY OF CHAR);
  BEGIN
    IF writeMacro THEN ModuleFile(outputDir, moduleName, ".mar", path)
    ELSIF writeObject THEN ModuleFile(outputDir, moduleName, ".obj", path)
    ELSE ModuleFile(outputDir, moduleName, ".image", path)
    END
  END ModuleOutputPath;

  (* The module's files EmitModule writes deleted, those there are *)
  PROCEDURE RemoveModuleFiles*(outputDir, moduleName: ARRAY OF CHAR);
    VAR path: ARRAY pathBufferLength OF CHAR; result: INTEGER;
  BEGIN
    (* not Files.Delete: voc's renames to a temp name *)
    IF writeMacro THEN ModuleFile(outputDir, moduleName, ".mar", path); result := Platform.Unlink(path) END;
    IF writeObject THEN ModuleFile(outputDir, moduleName, ".obj", path); result := Platform.Unlink(path) END;
    IF writeImage THEN ModuleFile(outputDir, moduleName, ".image", path); result := Platform.Unlink(path) END
  END RemoveModuleFiles;

  (* PLAN.md Phase 18 step 3 (doc/developer/vax-object-language.md,
     section 14.5): image as VaxImage prints it, to
     <outputDir>/<Module>.image: FALSE if the file could not be written *)
  PROCEDURE WriteImage(image: VaxImage.Module; moduleName, outputDir: ARRAY OF CHAR): BOOLEAN;
    VAR path: ARRAY pathBufferLength OF CHAR; f: Files.File; w: Files.Rider;
  BEGIN
    ModuleFile(outputDir, moduleName, ".image", path);
    f := Files.New(path);
    IF f = NIL THEN RETURN FALSE END;
    Files.Set(w, f, 0);
    VaxImage.Print(w, image);
    Files.Register(f); Files.Close(f);
    RETURN TRUE
  END WriteImage;

  (* The number of lines of the file name: its line feeds, and one more
     if its last line has none; 0 if it cannot be read *)
  PROCEDURE CountLines(name: ARRAY OF CHAR): LONGINT;
    VAR f: Files.File; r: Files.Rider; ch, last: CHAR; n: LONGINT;
  BEGIN
    f := Files.Old(name);
    IF f = NIL THEN RETURN 0 END;
    Files.Set(r, f, 0); n := 0; last := 0AX;
    Files.Read(r, ch);
    WHILE ~r.eof DO
      IF ch = 0AX THEN INC(n) END;
      last := ch; Files.Read(r, ch)
    END;
    Files.Close(f);
    IF last # 0AX THEN INC(n) END;
    RETURN n
  END CountLines;

  (* The source file being compiled, for the debugger records (poc -g;
     section 16.6) *)
  PROCEDURE DebugSource(): VaxObjectWriter.SourceFile;
    VAR s: VaxObjectWriter.SourceFile;
  BEGIN
    NEW(s);
    ObjectRecords.SourceAttributes(Diagnostics.fileName, s.name, s.created, s.endBlock, s.firstFree, s.format);
    s.lines := CountLines(Diagnostics.fileName);
    RETURN s
  END DebugSource;

  (* PLAN.md Phase 18 step 4 (section 15): image's object, to
     <outputDir>/<Module>.obj, its source the file being compiled, with
     the debugger records under -g (step 5): FALSE if the file could not
     be made *)
  PROCEDURE WriteObject(image: VaxImage.Module; moduleName, outputDir: ARRAY OF CHAR): BOOLEAN;
    VAR path: ARRAY pathBufferLength OF CHAR; f: ObjectRecords.File;
        source: VaxObjectWriter.SourceFile;
  BEGIN
    ModuleFile(outputDir, moduleName, ".obj", path);
    f := ObjectRecords.Create(path, VaxObjectWriter.recordSize);
    IF f = NIL THEN RETURN FALSE END;
    IF debug THEN source := DebugSource() ELSE source := NIL END;
    VaxObjectWriter.Write(image, Diagnostics.fileName, processor, source, f);
    ObjectRecords.Close(f);
    RETURN TRUE
  END WriteObject;

  (* The global symbols image defines remembered under moduleName, for
     GlobalSymbols, in the order they are defined *)
  PROCEDURE RememberSymbols(image: VaxImage.Module; moduleName: ARRAY OF CHAR);
    VAR e: Encoded; y: VaxImage.Symbol; u: Unit;
  BEGIN
    NEW(e); COPY(moduleName, e.name); e.symbols := NIL;
    y := VaxImage.LastDefinedSymbol(image);
    WHILE y # NIL DO
      NEW(u); COPY(y.name, u.name); u.next := e.symbols; e.symbols := u;
      y := VaxImage.NextSymbol(y)
    END;
    e.next := encoded; encoded := e
  END RememberSymbols;

  (* The module GenerateModule wrote last, as it encoded it, written as
     its image, its object or both, as writeImage and writeObject say:
     FALSE if the encoder reported an error or a file could not be
     written *)
  PROCEDURE WriteEncoded(moduleName, outputDir: ARRAY OF CHAR): BOOLEAN;
    VAR image: VaxImage.Module;
  BEGIN
    image := VaxEncoder.Finish();
    IF image # NIL THEN RememberSymbols(image, moduleName) END;
    RETURN (image # NIL) & (~writeImage OR WriteImage(image, moduleName, outputDir))
      & (~writeObject OR WriteObject(image, moduleName, outputDir))
  END WriteEncoded;

  (* The module GenerateModule wrote last as MACRO-32, to
     <outputDir>/<Module>.mar: FALSE if the file could not be made *)
  PROCEDURE WriteMacro32(moduleName, outputDir: ARRAY OF CHAR): BOOLEAN;
    VAR path: ARRAY pathBufferLength OF CHAR; f: Files.File; w: Files.Rider;
  BEGIN
    ModuleFile(outputDir, moduleName, ".mar", path);
    f := Files.New(path);
    IF f = NIL THEN RETURN FALSE END;
    Files.Set(w, f, 0);
    VaxInstructions.PrintAll(w, VaxCodeGenerator.ModuleLines());
    Files.Register(f); Files.Close(f);
    RETURN TRUE
  END WriteMacro32;

  (* module generated, with the program's start when it is the main
     module, isMain, and written as writeMacro, writeObject and writeImage
     say, in outputDir; path the first of its files (ModuleOutputPath):
     FALSE if one could not be written, or if the generator reported an
     error or a construct it cannot lower yet
     (VaxCodeGenerator.unsupportedCount), when none is left behind. *)
  PROCEDURE EmitModule*(module: SyntaxTree.ModuleNode; scope: SymbolTable.Scope; key, outputDir: ARRAY OF CHAR;
                        isMain: BOOLEAN; VAR path: ARRAY OF CHAR): BOOLEAN;
    VAR ok: BOOLEAN;
  BEGIN
    ModuleOutputPath(outputDir, module.name^, path);
    VaxCodeGenerator.encodeAsWritten := writeImage OR writeObject;
    VaxCodeGenerator.keepLines := writeMacro;
    ok := VaxCodeGenerator.GenerateModule(module, scope, key, isMain)
      & (~writeMacro OR WriteMacro32(module.name^, outputDir))
      & (~(writeImage OR writeObject) OR WriteEncoded(module.name^, outputDir));
    VaxCodeGenerator.ReleaseModule;
    IF ~ok THEN RemoveModuleFiles(outputDir, module.name^) END;
    RETURN ok
  END EmitModule;

  PROCEDURE Upper(s: ARRAY OF CHAR; VAR t: ARRAY OF CHAR);
    VAR i: INTEGER;
  BEGIN
    i := 0;
    WHILE (s[i] # 0X) & (i < LEN(t) - 1) DO
      IF (s[i] >= "a") & (s[i] <= "z") THEN t[i] := CHR(ORD(s[i]) - ORD("a") + ORD("A")) ELSE t[i] := s[i] END;
      INC(i)
    END;
    t[i] := 0X
  END Upper;

  (* Whether name is an ODS-2 file name without its type: 1 to 39
     letters, digits, "_", "$" and "-" (VMS 5.5 Guide to Using VMS, file
     specifications), FileNames' test with no "." (library item 9 step
     3) *)
  PROCEDURE IsVmsFileName*(name: ARRAY OF CHAR): BOOLEAN;
    VAR i: INTEGER;
  BEGIN
    i := 0;
    WHILE (i < LEN(name)) & (name[i] # 0X) DO
      IF name[i] = "." THEN RETURN FALSE END;
      INC(i)
    END;
    RETURN FileNames.IsValidName(FileNames.vms, name)
  END IsVmsFileName;

  PROCEDURE WriteText(VAR w: Files.Rider; s: ARRAY OF CHAR);
    VAR i: INTEGER;
  BEGIN
    i := 0;
    WHILE (i < LEN(s)) & (s[i] # 0X) DO Files.Write(w, s[i]); INC(i) END
  END WriteText;

  PROCEDURE WriteLine(VAR w: Files.Rider; s: ARRAY OF CHAR);
  BEGIN
    WriteText(w, s); Files.Write(w, 0AX)
  END WriteLine;

  (* Whether a and b are one file name on VMS, which ignores case *)
  PROCEDURE IsSameVmsName*(a, b: ARRAY OF CHAR): BOOLEAN;
    VAR ua, ub: ARRAY 72 OF CHAR;
  BEGIN
    Upper(a, ua); Upper(b, ub);
    RETURN ua = ub
  END IsSameVmsName;

  (* Lines of a procedure that stop it, with a message, unless the
     logical name POC$LIB_<NEED> is defined, as library need's setup
     procedure defines it (section 18, proposal 6); user the library or
     program that needs it, uppercased, label a label of its own *)
  PROCEDURE WriteNeedCheck(VAR w: Files.Rider; user, need, label: ARRAY OF CHAR);
    VAR line: ARRAY 300 OF CHAR;
  BEGIN
    COPY('$ IF F$TRNLNM("POC$LIB_', line); Append(line, need); Append(line, '") .NES. "" THEN GOTO ');
    Append(line, label); WriteLine(w, line);
    COPY('$ WRITE SYS$ERROR "', line); Append(line, user); Append(line, " needs library ");
    Append(line, need); Append(line, ": run its "); Append(line, need);
    Append(line, '_SETUP.COM first"'); WriteLine(w, line);
    WriteLine(w, "$ EXIT %X1000002C"); (* SS$_ABORT, its message inhibited: the line above is it *)
    COPY("$", line); Append(line, label); Append(line, ":"); WriteLine(w, line)
  END WriteNeedCheck;

  (* Lines of a procedure that convert each of units' <UNIT>.OBJ that has
     fixed-length records - poc's counted records, sent from Linux or a BSD
     in binary - with OBJCONVERT (tools/objconvert), the kit's SETUP.COM's
     symbol, into a new version, and delete the old one; an object already
     converted is left alone (section 17, proposal 3). count numbers their
     labels: those before, and on return those written too. *)
  PROCEDURE WriteConversions(VAR w: Files.Rider; units: Unit; VAR count: INTEGER);
    VAR u: Unit; name: ARRAY 64 OF CHAR; line: ARRAY 200 OF CHAR; label: ARRAY 24 OF CHAR;
  BEGIN
    u := units;
    WHILE u # NIL DO
      Upper(u.name, name); INC(count);
      COPY("CONVERTED_", label); line[0] := 0X; AppendInt(line, count); Append(label, line);
      COPY('$ IF F$FILE_ATTRIBUTES("', line); Append(line, name);
      Append(line, '.OBJ", "RFM") .NES. "FIX" THEN GOTO '); Append(line, label); WriteLine(w, line);
      COPY("$ OBJCONVERT ", line); Append(line, name); Append(line, ".OBJ "); Append(line, name);
      Append(line, ".OBJ"); WriteLine(w, line);
      COPY("$ DELETE/NOLOG ", line); Append(line, name); Append(line, ".OBJ;-1"); WriteLine(w, line);
      COPY("$", line); Append(line, label); Append(line, ":"); WriteLine(w, line);
      u := u.next
    END
  END WriteConversions;

  (* Lines of a procedure's opening comment that say it converts objects,
     when it does *)
  PROCEDURE WriteConversionComment(VAR w: Files.Rider; converts: BOOLEAN);
  BEGIN
    IF converts THEN
      WriteLine(w, "$ ! An object sent in binary from Linux or a BSD, fixed-length records,");
      WriteLine(w, "$ ! is converted first, by OBJCONVERT, which poc's SETUP.COM defines.")
    END
  END WriteConversionComment;

  (* The first part in s, if there is one, deleted, as DCL's "-" does *)
  PROCEDURE Delete(VAR s: ARRAY OF CHAR; part: ARRAY OF CHAR);
    VAR i, j: INTEGER;
  BEGIN
    i := 0;
    WHILE s[i] # 0X DO
      j := 0; WHILE (part[j] # 0X) & (s[i + j] = part[j]) DO INC(j) END;
      IF part[j] = 0X THEN
        WHILE s[i + j] # 0X DO s[i] := s[i + j]; INC(i) END;
        s[i] := 0X
      ELSE INC(i)
      END
    END
  END Delete;

  (* A rooted directory's complete name, DUA1:[A.][B] or DUA1:[A.][000000],
     as RMS gives it, made the plain DUA1:[A.B] or DUA1:[A], since SET
     DEFAULT refuses the other (%RMS-F-DIR; found on the development
     system, 2026-12-24); any other is left alone *)
  PROCEDURE JoinRoot*(VAR directory: ARRAY OF CHAR);
  BEGIN
    Delete(directory, "]["); Delete(directory, ".000000")
  END JoinRoot;

  (* Lines of a procedure that go to directory, or when that is empty to
     the procedure's own, from where every way out comes back
     (WriteLeaveDirectory), Ctrl/Y's too: section 24.4. They set POC_HERE,
     the directory it was run from, and POC_DIR, its own, a rooted one's
     two parts joined as JoinRoot joins them. *)
  PROCEDURE WriteEnterDirectory(VAR w: Files.Rider; directory: ARRAY OF CHAR);
    VAR line: ARRAY 300 OF CHAR;
  BEGIN
    WriteLine(w, '$ POC_HERE = F$ENVIRONMENT("DEFAULT")');
    WriteLine(w, '$ POC_DIR = F$ENVIRONMENT("PROCEDURE")');
    WriteLine(w, '$ POC_DIR = F$PARSE(POC_DIR,,,"DEVICE") + F$PARSE(POC_DIR,,,"DIRECTORY")');
    WriteLine(w, '$ POC_DIR = POC_DIR - "][" - ".000000"');
    WriteLine(w, "$ ON WARNING THEN GOTO POC_DONE");
    WriteLine(w, "$ ON CONTROL_Y THEN GOTO POC_STOPPED");
    COPY("$ SET DEFAULT ", line);
    IF directory[0] = 0X THEN Append(line, "'POC_DIR'") ELSE Append(line, directory) END;
    WriteLine(w, line)
  END WriteEnterDirectory;

  (* The end of a procedure that WriteEnterDirectory's lines began: it
     exits with the last command's status, or after Ctrl/Y with SS$_ABORT,
     its message inhibited, since SS$_CONTROLY's severity is success *)
  PROCEDURE WriteLeaveDirectory(VAR w: Files.Rider);
  BEGIN
    WriteLine(w, "$POC_DONE:");
    WriteLine(w, "$ POC_STATUS = $STATUS");
    WriteLine(w, "$ SET DEFAULT 'POC_HERE'");
    WriteLine(w, "$ EXIT 'POC_STATUS'");
    WriteLine(w, "$POC_STOPPED:");
    WriteLine(w, "$ SET DEFAULT 'POC_HERE'");
    WriteLine(w, "$ EXIT %X1000002C")
  END WriteLeaveDirectory;

  (* The DCL procedure at path that assembles units, each <UNIT>.MAR in the
     directory it runs in - or with objects, each <UNIT>.OBJ poc wrote
     there, assembles nothing (PLAN.md Phase 18 step 6; doc/developer/
     vax-object-language.md, section 17), converting each first when
     convertObjects - and, when image is not empty, links them with
     poc's runtime into <IMAGE>.EXE, units the program's modules with the
     main one last; source names the file poc was given, for its comment.
     Each MACRO and the LINK stop it at a warning, so that %LINK-W-MULDEF,
     two modules defining one symbol, fails the build (section 5.1, layer
     1), and it exits with the status of the step that stopped it, or of
     the last. The objects are listed in an options file, <IMAGE>.OPT, the
     main module's first, since DCL limits a command's length and poc's
     own program has over forty modules; POCRTL.OBJ is in the directory
     POC$RTL names, when that logical name is defined, else in the current
     one. With libraries, the libraries the program takes modules from,
     in link order (Phase 17 step 1, section 18), it first checks that
     each one's setup procedure has been run (POC$LIB_<NAME>), and links
     each one's object library, POC$LIB_<NAME>:<NAME>.OLB, or with shared
     its shareable image, POC$LIB_<NAME>:<NAME>.EXE; when POCRTL is one of
     them, the runtime is its, and POCRTL.OBJ is not linked. With tables,
     command tables (Phase 17 step 5, section 23), each <TABLE>.CLD is
     compiled by SET COMMAND/OBJECT into <TABLE>.OBJ, listed after the
     modules. With options, lines for the options file (poc -link), they
     follow the libraries. With named, the object files named on the
     command line (section 13.1), each <OBJECT>.OBJ is listed after the
     command tables, converted first when convertNamedObjects. With
     debugging (poc -g) it links /DEBUG, and assembles /DEBUG too (section
     17, proposal 5). With directory, the units' directory in full, it
     goes there itself, from wherever it is run, and links <IMAGE>.EXE
     beside itself (section 24.2); POCRTL.OBJ's current directory is then
     the one it was run from. FALSE if the file could not be written. *)
  PROCEDURE WriteBuildProcedure*(path, source, image, directory: ARRAY OF CHAR; units, libraries, tables, named: Unit;
                                 options: OptionLine; shared, objects, debugging: BOOLEAN): BOOLEAN;
    VAR f: Files.File; w: Files.Rider; u, main: Unit; o: OptionLine; name, imageName: ARRAY 64 OF CHAR;
        line: ARRAY 200 OF CHAR; label: ARRAY 16 OF CHAR; count: INTEGER; rtlLibrary, convertNamed: BOOLEAN;

    (* the opening comment's lines on where to run it, section the design's
       and kind the units' files *)
    PROCEDURE WriteWhere(section, kind: ARRAY OF CHAR);
      VAR line: ARRAY 200 OF CHAR;
    BEGIN
      COPY("$ ! (doc/developer/", line); Append(line, section);
      IF directory[0] = 0X THEN
        Append(line, "). Run it where"); WriteLine(w, line);
        COPY("$ ! the modules' ", line); Append(line, kind); Append(line, " files are.")
      ELSE
        Append(line, "). It goes itself"); WriteLine(w, line);
        COPY("$ ! to the directory of the modules' ", line); Append(line, kind); Append(line, " files.")
      END;
      WriteLine(w, line)
    END WriteWhere;

  BEGIN
    convertNamed := (named # NIL) & convertNamedObjects;
    rtlLibrary := FALSE; u := libraries;
    WHILE u # NIL DO
      IF IsSameVmsName(u.name, runtimeLibrary) THEN rtlLibrary := TRUE END;
      u := u.next
    END;
    f := Files.New(path);
    IF f = NIL THEN RETURN FALSE END;
    Files.Set(w, f, 0);
    Upper(image, imageName);
    COPY("$ ! Written by poc for ", line); Append(line, source);
    IF objects THEN
      IF image[0] # 0X THEN Append(line, ": links its modules' objects into ");
        Append(line, imageName); Append(line, ".EXE")
      ELSE Append(line, ": converts its modules' objects")
      END;
      WriteLine(w, line);
      WriteWhere("vax-object-language.md, section 17", ".OBJ");
      WriteConversionComment(w, convertObjects OR convertNamed)
    ELSE
      IF image[0] # 0X THEN Append(line, ": assembles its modules and links ");
        Append(line, imageName); Append(line, ".EXE")
      ELSE Append(line, ": assembles its modules")
      END;
      WriteLine(w, line);
      WriteWhere("vax-macro32-backend.md, section 13", ".MAR");
      WriteConversionComment(w, convertNamed)
    END;
    IF (image[0] # 0X) & ~rtlLibrary THEN
      WriteLine(w, "$ ! poc's runtime, POCRTL.OBJ, is taken from POC$RTL: when that");
      WriteLine(w, "$ ! logical name is defined, else from the current directory.")
    END;
    IF libraries # NIL THEN
      WriteLine(w, "$ ! The libraries it uses are found by the logical names their setup");
      WriteLine(w, "$ ! procedures define (section 18).")
    END;
    WriteLine(w, "$ ON WARNING THEN EXIT $STATUS");
    count := 0; u := libraries;
    WHILE u # NIL DO
      Upper(u.name, name); INC(count);
      COPY("NEED_", label); line[0] := 0X; AppendInt(line, count); Append(label, line);
      COPY("program ", line); Append(line, imageName);
      WriteNeedCheck(w, line, name, label);
      u := u.next
    END;
    IF directory[0] # 0X THEN WriteEnterDirectory(w, directory) END;
    count := 0;
    IF objects & convertObjects THEN WriteConversions(w, units, count) END;
    IF convertNamed THEN WriteConversions(w, named, count) END;
    u := units; main := NIL;
    WHILE u # NIL DO
      IF ~objects THEN
        Upper(u.name, name);
        IF debugging THEN COPY("$ MACRO/DEBUG/OBJECT ", line) ELSE COPY("$ MACRO/OBJECT ", line) END;
        Append(line, name); Append(line, ".MAR");
        WriteLine(w, line)
      END;
      main := u; u := u.next
    END;
    u := tables;
    WHILE u # NIL DO
      Upper(u.name, name);
      COPY("$ SET COMMAND/OBJECT=", line); Append(line, name); Append(line, ".OBJ ");
      Append(line, name); Append(line, ".CLD");
      WriteLine(w, line);
      u := u.next
    END;
    IF (image[0] # 0X) & (main # NIL) THEN
      COPY("$ CREATE ", line); Append(line, imageName); Append(line, ".OPT"); WriteLine(w, line);
      Upper(main.name, name); COPY(name, line); Append(line, ".OBJ"); WriteLine(w, line);
      u := units;
      WHILE u # main DO
        Upper(u.name, name); COPY(name, line); Append(line, ".OBJ"); WriteLine(w, line);
        u := u.next
      END;
      u := tables;
      WHILE u # NIL DO
        Upper(u.name, name); COPY(name, line); Append(line, ".OBJ"); WriteLine(w, line);
        u := u.next
      END;
      u := named;
      WHILE u # NIL DO
        Upper(u.name, name); COPY(name, line); Append(line, ".OBJ"); WriteLine(w, line);
        u := u.next
      END;
      u := libraries;
      WHILE u # NIL DO
        Upper(u.name, name);
        COPY("POC$LIB_", line); Append(line, name); Append(line, ":"); Append(line, name);
        IF shared THEN Append(line, ".EXE/SHAREABLE") ELSE Append(line, ".OLB/LIBRARY") END;
        WriteLine(w, line);
        u := u.next
      END;
      o := options;
      WHILE o # NIL DO WriteLine(w, o.text); o := o.next END;
      IF ~rtlLibrary THEN
        IF directory[0] = 0X THEN WriteLine(w, '$ RTL = "POCRTL.OBJ"')
        ELSE WriteLine(w, '$ RTL = POC_HERE + "POCRTL.OBJ"')
        END;
        WriteLine(w, '$ IF F$TRNLNM("POC$RTL") .NES. "" THEN RTL = "POC$RTL:POCRTL.OBJ"')
      END;
      IF debugging THEN COPY("$ LINK/DEBUG/EXECUTABLE=", line) ELSE COPY("$ LINK/EXECUTABLE=", line) END;
      IF directory[0] # 0X THEN Append(line, "'POC_DIR'") END;
      Append(line, imageName); Append(line, ".EXE ");
      Append(line, imageName); Append(line, ".OPT/OPTIONS");
      IF ~rtlLibrary THEN Append(line, ", 'RTL'") END;
      WriteLine(w, line)
    END;
    IF directory[0] = 0X THEN WriteLine(w, "$ EXIT $STATUS") ELSE WriteLeaveDirectory(w) END;
    Files.Register(f); Files.Close(f);
    RETURN TRUE
  END WriteBuildProcedure;

  (* Whether line is <prefix><symbol><suffix>, symbol made of MACRO's
     symbol characters, at least one; symbol is set when it is *)
  PROCEDURE SymbolBetween(line, prefix, suffix: ARRAY OF CHAR; VAR symbol: ARRAY OF CHAR): BOOLEAN;
    VAR i, j, k: INTEGER; ch: CHAR;
  BEGIN
    i := 0;
    WHILE prefix[i] # 0X DO
      IF line[i] # prefix[i] THEN RETURN FALSE END;
      INC(i)
    END;
    j := 0; ch := line[i];
    WHILE (ch >= "A") & (ch <= "Z") OR (ch >= "0") & (ch <= "9") OR (ch = "_") OR (ch = "$") DO
      IF j < LEN(symbol) - 1 THEN symbol[j] := ch; INC(j) END;
      INC(i); ch := line[i]
    END;
    symbol[j] := 0X;
    k := 0;
    WHILE suffix[k] # 0X DO
      IF line[i + k] # suffix[k] THEN RETURN FALSE END;
      INC(k)
    END;
    RETURN j > 0
  END SymbolBetween;

  (* The global symbols the .mar file at path defines, in the order it
     defines them, appended to symbols: a label "<symbol>::", a direct
     assignment "<symbol> == ", and an ".ENTRY", which MACRO makes global
     (MACRO 5.4, section 3.3) - what poc writes for an exported variable,
     procedure or type descriptor, <MODULE>_INIT and the key POC_K1_<key>
     (sections 5 and 18). FALSE if the file cannot be read. *)
  PROCEDURE ReadGlobalSymbols*(path: ARRAY OF CHAR; VAR symbols: Unit): BOOLEAN;
    VAR f: Files.File; r: Files.Rider; line: ARRAY 512 OF CHAR; symbol: ARRAY 64 OF CHAR;
        u, last: Unit; tab: ARRAY 2 OF CHAR; entry: ARRAY 9 OF CHAR;
  BEGIN
    f := Files.Old(path);
    IF f = NIL THEN RETURN FALSE END;
    tab[0] := 09X; tab[1] := 0X;
    COPY(tab, entry); Append(entry, ".ENTRY"); Append(entry, tab);
    last := symbols;
    IF last # NIL THEN WHILE last.next # NIL DO last := last.next END END;
    Files.Set(r, f, 0);
    LOOP
      Files.ReadLine(r, line);
      IF r.eof & (line[0] = 0X) THEN EXIT END;
      IF SymbolBetween(line, "", "::", symbol) OR SymbolBetween(line, "", " == ", symbol)
         OR SymbolBetween(line, entry, ",", symbol) THEN
        NEW(u); COPY(symbol, u.name); u.next := NIL;
        IF last = NIL THEN symbols := u ELSE last.next := u END;
        last := u
      END;
      IF r.eof THEN EXIT END
    END;
    Files.Close(f);
    RETURN TRUE
  END ReadGlobalSymbols;

  (* The global symbols module moduleName defines, appended to symbols:
     with objects, those of its image, as it was encoded in this run (PLAN.md
     Phase 18 step 6; doc/developer/vax-object-language.md, section 17,
     proposal 6), else those of its MACRO-32 in outputDir
     (ReadGlobalSymbols), in the order the module defines them either way,
     so that a library's procedure lists one module's alike whichever way
     it is built. FALSE if neither is there. *)
  PROCEDURE GlobalSymbols*(outputDir, moduleName: ARRAY OF CHAR; objects: BOOLEAN; VAR symbols: Unit): BOOLEAN;
    VAR e: Encoded; u, v, last: Unit; path: ARRAY pathBufferLength OF CHAR;
  BEGIN
    IF ~objects THEN ModuleFilePath(outputDir, moduleName, path); RETURN ReadGlobalSymbols(path, symbols) END;
    e := encoded;
    WHILE (e # NIL) & (e.name # moduleName) DO e := e.next END;
    IF e = NIL THEN RETURN FALSE END;
    last := symbols;
    IF last # NIL THEN WHILE last.next # NIL DO last := last.next END END;
    u := e.symbols;
    WHILE u # NIL DO
      NEW(v); v.name := u.name; v.next := NIL;
      IF last = NIL THEN symbols := v ELSE last.next := v END;
      last := v; u := u.next
    END;
    RETURN TRUE
  END GlobalSymbols;

  (* The object poc wrote at from copied to to (ObjectRecords.Copy): a
     library's installed (section 17, proposal 6). FALSE if it could not be. *)
  PROCEDURE CopyObject*(from, to: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN ObjectRecords.Copy(from, to)
  END CopyObject;

  (* Whether the file at path is an object poc can copy for VMS
     (ObjectRecords.IsCounted; section 13.1) *)
  PROCEDURE IsCountedObject*(path: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN ObjectRecords.IsCounted(path)
  END IsCountedObject;

  (* The entry points the object at path defines, appended to symbols in
     the order its GSD records define them: each one of an EPM, EPMW, PRO
     or PROW subrecord (the Linker manual, AA-LA62A, section 7.3), which a
     library the object is in makes UNIVERSAL= (section 13.1, proposal 6).
     Every other subrecord of types 0 to 12, the object language's, is
     stepped over. FALSE if the object cannot be read (on Unix, one
     IsCountedObject takes), or a GSD record holds a subrecord of another
     type or one that runs past its end. *)
  PROCEDURE ReadObjectEntryPoints*(path: ARRAY OF CHAR; VAR symbols: Unit): BOOLEAN;
    CONST
      gsdRecord = 1;
      sectionDefinition = 0; symbolSpecification = 1; entryPoint = 2; procedure = 3;
      wordSymbol = 4; wordEntryPoint = 5; wordProcedure = 6; identCheck = 7; environment = 8;
      localSymbol = 9; localEntryPoint = 10; localProcedure = 11; sharedSectionDefinition = 12;
    VAR f: ObjectRecords.File; record: ARRAY VaxObjectWriter.recordSize OF CHAR; name: ARRAY 32 OF CHAR;
        length, at, type, flags, count, i: INTEGER; ok: BOOLEAN; u, last: Unit;

    (* the byte at at, at moved past it; 0, and ok FALSE, past the record's end *)
    PROCEDURE NextByte(): INTEGER;
    BEGIN
      IF at >= length THEN ok := FALSE; RETURN 0 END;
      INC(at);
      RETURN ORD(record[at - 1])
    END NextByte;

    PROCEDURE SkipBytes(n: INTEGER);
    BEGIN
      at := at + n;
      IF at > length THEN ok := FALSE END
    END SkipBytes;

    (* a counted name, at most 31 characters, read into name *)
    PROCEDURE ReadName;
      VAR n, k: INTEGER;
    BEGIN
      n := NextByte();
      IF n >= LEN(name) THEN ok := FALSE END;
      k := 0;
      WHILE ok & (k < n) DO name[k] := CHR(NextByte()); INC(k) END;
      name[k] := 0X
    END ReadName;

  BEGIN
    f := ObjectRecords.Open(path);
    IF f = NIL THEN RETURN FALSE END;
    last := symbols;
    IF last # NIL THEN WHILE last.next # NIL DO last := last.next END END;
    ok := TRUE;
    WHILE ok & ObjectRecords.Get(f, record, length) DO
      IF (length > 0) & (ORD(record[0]) = gsdRecord) THEN
        at := 1;
        WHILE ok & (at < length) DO
          type := NextByte();
          IF (type = sectionDefinition) OR (type = sharedSectionDefinition) THEN
            SkipBytes(7); (* alignment, flags, allocation *)
            IF type = sharedSectionDefinition THEN SkipBytes(4) END; (* base *)
            ReadName
          ELSIF (type = symbolSpecification) OR (type = wordSymbol) OR (type = localSymbol) THEN
            SkipBytes(1); flags := NextByte(); SkipBytes(1); (* data type, flags *)
            IF type = localSymbol THEN SkipBytes(2) END; (* environment *)
            IF ODD(flags DIV 2) THEN (* a definition: section and value *)
              IF type = symbolSpecification THEN SkipBytes(5) ELSE SkipBytes(6) END
            END;
            ReadName
          ELSIF (type = entryPoint) OR (type = procedure) OR (type = wordEntryPoint) OR (type = wordProcedure)
                OR (type = localEntryPoint) OR (type = localProcedure) THEN
            SkipBytes(3); (* data type, flags *)
            IF (type = localEntryPoint) OR (type = localProcedure) THEN SkipBytes(2) END; (* environment *)
            IF (type = entryPoint) OR (type = procedure) THEN SkipBytes(7) ELSE SkipBytes(8) END;
            ReadName;
            IF (type = procedure) OR (type = wordProcedure) OR (type = localProcedure) THEN
              SkipBytes(1); count := NextByte(); (* the arguments, at least and at most *)
              i := 0;
              WHILE ok & (i < count) DO SkipBytes(1); SkipBytes(NextByte()); INC(i) END
            END;
            IF ok & (type # localEntryPoint) & (type # localProcedure) THEN
              NEW(u); COPY(name, u.name); u.next := NIL;
              IF last = NIL THEN symbols := u ELSE last.next := u END;
              last := u
            END
          ELSIF type = identCheck THEN
            SkipBytes(2); ReadName; SkipBytes(NextByte()); ReadName (* flags, entity, ident, object *)
          ELSIF type = environment THEN
            SkipBytes(4); ReadName (* flags, environment *)
          ELSE
            ok := FALSE
          END
        END
      END
    END;
    ObjectRecords.Close(f);
    RETURN ok
  END ReadObjectEntryPoints;

  (* The text file from copied to the file to, a line at a time, as
     poc on VMS can as well as on Unix (no cp there): a hand-written .mar
     put in a library (section 18). FALSE if either cannot be opened, or a
     line is longer than 1023 characters. *)
  PROCEDURE CopyText*(from, to: ARRAY OF CHAR): BOOLEAN;
    VAR f, g: Files.File; r, w: Files.Rider; line: ARRAY 1024 OF CHAR; n: INTEGER; ok: BOOLEAN;
  BEGIN
    f := Files.Old(from);
    IF f = NIL THEN RETURN FALSE END;
    g := Files.New(to);
    IF g = NIL THEN Files.Close(f); RETURN FALSE END;
    Files.Set(r, f, 0); Files.Set(w, g, 0); ok := TRUE;
    LOOP
      Files.ReadLine(r, line);
      IF r.eof & (line[0] = 0X) THEN EXIT END;
      n := 0; WHILE line[n] # 0X DO INC(n) END;
      IF n >= LEN(line) - 1 THEN ok := FALSE END;
      WriteLine(w, line);
      IF r.eof THEN EXIT END
    END;
    Files.Close(f);
    Files.Register(g); Files.Close(g);
    RETURN ok
  END CopyText;


  (* Whether name can name a VAX library: a VMS file name (IsVmsFileName)
     of at most 33 characters, room for its "_SETUP" procedure's name *)
  PROCEDURE IsLibraryName*(name: ARRAY OF CHAR): BOOLEAN;
    VAR i: INTEGER;
  BEGIN
    i := 0; WHILE (i < LEN(name)) & (name[i] # 0X) DO INC(i) END;
    RETURN IsVmsFileName(name) & (i <= 33)
  END IsLibraryName;


  (* The DCL procedures of the VAX library name in the directory dir (its
     tuple directory, section 18, proposal 1), units its modules, in the
     order MACRO takes them, parts its hand-written .MAR files, named the
     object files named on the command line (section 13.1, proposal 6),
     needs the libraries it needs, in link order, options lines for its
     image's options file (poc -link), and symbols the global symbols of
     them all. <name>_build.com, run on VMS from any directory, goes to its
     own, which holds the library's files (section 24.3), assembles them - with objects, the modules are each
     <UNIT>.OBJ poc wrote, converted first when convertObjects, and only
     the parts are assembled (PLAN.md Phase 18 step 6; doc/developer/
     vax-object-language.md, section 17, proposals 3 and 6), and each of
     named is <OBJECT>.OBJ, converted first when convertNamedObjects -
     makes the object library <NAME>.OLB,
     one module at a time (LIBRARY/INSERT refuses a global symbol the
     library has already, section 18.1), and links the shareable image
     <NAME>.EXE from them and the needed libraries' images - the modules
     taken from <NAME>.OLB by /INCLUDE, so that LINK holds one file open
     however many there are, not one for each, which the quotas of a
     process stop near a hundred (section 18.5); the hand-written parts,
     whose module names need not be their files', and named, as objects - with
     every global symbol UNIVERSAL= (proposal 2) and no GSMATCH= (proposal
     3); it stops at a warning, as -build's does, and first, with a
     message, when a needed library's setup procedure has not been run.
     <name>_setup.com defines POC$LIB_<NAME>, the directory it is in, and
     <NAME>, its image, the logical name the image activator looks for
     (proposal 6). Neither procedure is <name>.com: once the setup has
     defined the logical name <NAME>, "@<NAME>" would be its image, since
     RMS takes a file specification without punctuation as a logical name
     (found on the development system, 2026-10-12). FALSE if a file could
     not be written. *)
  PROCEDURE WriteLibraryProcedures*(dir, name: ARRAY OF CHAR; units, parts, named, needs: Unit;
                                    options: OptionLine; symbols: Unit; objects: BOOLEAN): BOOLEAN;
    VAR f: Files.File; w: Files.Rider; u: Unit; o: OptionLine; libName, unitName: ARRAY 64 OF CHAR;
        line: ARRAY 300 OF CHAR; label: ARRAY 16 OF CHAR; file: ARRAY 64 OF CHAR;
        path: ARRAY pathBufferLength OF CHAR; count: INTEGER; convertNamed: BOOLEAN;
  BEGIN
    convertNamed := (named # NIL) & convertNamedObjects;
    Upper(name, libName);
    COPY(name, file); Append(file, "_build.com");
    IF ~Directories.MakePath(dir, file, path) THEN Diagnostics.CannotName(dir, file); RETURN FALSE END;
    f := Files.New(path);
    IF f = NIL THEN RETURN FALSE END;
    Files.Set(w, f, 0);
    COPY("$ ! Written by poc: builds the library ", line); Append(line, libName); Append(line, ", ");
    Append(line, libName); Append(line, ".OLB and ");
    Append(line, libName); Append(line, ".EXE"); WriteLine(w, line);
    WriteLine(w, "$ ! (doc/developer/vax-macro32-backend.md, section 18). It goes to its own");
    IF ~objects & (named # NIL) THEN WriteLine(w, "$ ! directory, for the library's .MAR and .OBJ files. Run it once the")
    ELSIF ~objects THEN WriteLine(w, "$ ! directory, for the library's .MAR files. Run it once the")
    ELSIF parts # NIL THEN WriteLine(w, "$ ! directory, for the library's .OBJ and .MAR files. Run it once the")
    ELSE WriteLine(w, "$ ! directory, for the library's .OBJ files. Run it once the")
    END;
    WriteLine(w, "$ ! setup procedure of each library it needs has been run.");
    WriteConversionComment(w, objects & convertObjects OR convertNamed);
    WriteLine(w, "$ ON WARNING THEN EXIT $STATUS");
    count := 0; u := needs;
    WHILE u # NIL DO
      Upper(u.name, unitName); INC(count);
      COPY("NEED_", label); line[0] := 0X; AppendInt(line, count); Append(label, line);
      COPY("library ", line); Append(line, libName);
      WriteNeedCheck(w, line, unitName, label);
      u := u.next
    END;
    WriteEnterDirectory(w, "");
    count := 0;
    IF objects & convertObjects THEN WriteConversions(w, units, count) END;
    IF convertNamed THEN WriteConversions(w, named, count) END;
    IF objects THEN u := NIL ELSE u := units END;
    WHILE u # NIL DO
      Upper(u.name, unitName);
      COPY("$ MACRO/OBJECT ", line); Append(line, unitName); Append(line, ".MAR"); WriteLine(w, line);
      u := u.next
    END;
    u := parts;
    WHILE u # NIL DO
      Upper(u.name, unitName);
      COPY("$ MACRO/OBJECT ", line); Append(line, unitName); Append(line, ".MAR"); WriteLine(w, line);
      u := u.next
    END;
    COPY("$ LIBRARY/CREATE/OBJECT ", line); Append(line, libName); Append(line, ".OLB"); WriteLine(w, line);
    u := units;
    WHILE u # NIL DO
      Upper(u.name, unitName);
      COPY("$ LIBRARY/INSERT ", line); Append(line, libName); Append(line, ".OLB ");
      Append(line, unitName); Append(line, ".OBJ"); WriteLine(w, line);
      u := u.next
    END;
    u := parts;
    WHILE u # NIL DO
      Upper(u.name, unitName);
      COPY("$ LIBRARY/INSERT ", line); Append(line, libName); Append(line, ".OLB ");
      Append(line, unitName); Append(line, ".OBJ"); WriteLine(w, line);
      u := u.next
    END;
    u := named;
    WHILE u # NIL DO
      Upper(u.name, unitName);
      COPY("$ LIBRARY/INSERT ", line); Append(line, libName); Append(line, ".OLB ");
      Append(line, unitName); Append(line, ".OBJ"); WriteLine(w, line);
      u := u.next
    END;
    COPY("$ CREATE ", line); Append(line, libName); Append(line, ".OPT"); WriteLine(w, line);
    IF units # NIL THEN
      COPY(libName, line); Append(line, ".OLB/INCLUDE=(-"); WriteLine(w, line);
      u := units;
      WHILE u # NIL DO
        Upper(u.name, unitName); COPY(unitName, line);
        IF u.next # NIL THEN Append(line, ",-") ELSE Append(line, ")") END;
        WriteLine(w, line); u := u.next
      END
    END;
    u := parts;
    WHILE u # NIL DO Upper(u.name, unitName); COPY(unitName, line); Append(line, ".OBJ"); WriteLine(w, line); u := u.next END;
    u := named;
    WHILE u # NIL DO Upper(u.name, unitName); COPY(unitName, line); Append(line, ".OBJ"); WriteLine(w, line); u := u.next END;
    u := needs;
    WHILE u # NIL DO Upper(u.name, unitName); COPY(unitName, line); Append(line, "/SHAREABLE"); WriteLine(w, line); u := u.next END;
    o := options;
    WHILE o # NIL DO WriteLine(w, o.text); o := o.next END;
    u := symbols;
    WHILE u # NIL DO COPY("UNIVERSAL=", line); Append(line, u.name); WriteLine(w, line); u := u.next END;
    COPY("$ LINK/SHAREABLE=", line); Append(line, libName); Append(line, ".EXE ");
    Append(line, libName); Append(line, ".OPT/OPTIONS"); WriteLine(w, line);
    WriteLeaveDirectory(w);
    Files.Register(f); Files.Close(f);

    COPY(name, file); Append(file, "_setup.com");
    IF ~Directories.MakePath(dir, file, path) THEN Diagnostics.CannotName(dir, file); RETURN FALSE END;
    f := Files.New(path);
    IF f = NIL THEN RETURN FALSE END;
    Files.Set(w, f, 0);
    COPY("$ ! Written by poc: defines the logical names of the library ", line); Append(line, libName);
    WriteLine(w, line);
    WriteLine(w, "$ ! (doc/developer/vax-macro32-backend.md, section 18, proposal 6):");
    COPY("$ ! POC$LIB_", line); Append(line, libName); Append(line, ", the directory this procedure is in, and ");
    Append(line, libName); Append(line, ",");
    WriteLine(w, line);
    WriteLine(w, "$ ! its shareable image, which the image activator looks for. Run it");
    WriteLine(w, "$ ! once a session, or from LOGIN.COM, before building or running a");
    WriteLine(w, "$ ! program that uses the library.");
    WriteLine(w, '$ PROC = F$ENVIRONMENT("PROCEDURE")');
    WriteLine(w, '$ DIR = F$PARSE(PROC,,,"DEVICE") + F$PARSE(PROC,,,"DIRECTORY")');
    COPY("$ DEFINE/NOLOG POC$LIB_", line); Append(line, libName); Append(line, " 'DIR'"); WriteLine(w, line);
    COPY("$ DEFINE/NOLOG ", line); Append(line, libName); Append(line, " 'DIR'"); Append(line, libName);
    Append(line, ".EXE"); WriteLine(w, line);
    WriteLine(w, "$ EXIT 1");
    Files.Register(f); Files.Close(f);
    RETURN TRUE
  END WriteLibraryProcedures;

BEGIN
  writeMacro := TRUE; writeImage := FALSE; writeObject := FALSE; convertObjects := FALSE; convertNamedObjects := FALSE; debug := FALSE; processor := "Peaseblossom poc";
  encoded := NIL
END VaxToolchainDriver.
