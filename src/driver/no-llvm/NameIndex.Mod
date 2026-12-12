MODULE NameIndex;
(* -index's index writer as poc for VAX/VMS has it, which is built without
   the LLVM driver (tools/bootstrap/vax-v1): not there, so that its image
   stays as it was. src/driver/llvm/NameIndex.Mod is the real one. *)

  IMPORT SyntaxTree;

  (* FALSE: this poc has no -index *)
  PROCEDURE Available*(): BOOLEAN;
  BEGIN
    RETURN FALSE
  END Available;

  PROCEDURE Start*;
  END Start;

  PROCEDURE Finish*(module: SyntaxTree.ModuleNode);
  END Finish;

END NameIndex.
