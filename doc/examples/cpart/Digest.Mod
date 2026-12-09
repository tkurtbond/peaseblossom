MODULE Digest;
  IMPORT Out, Hash;
BEGIN
  Out.Hex(Hash.Of("Oberon")); Out.Ln
END Digest.
