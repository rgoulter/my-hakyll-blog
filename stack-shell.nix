{
  nixpkgs ? import <nixpkgs> {},
  compiler ? "ghc910",
}:
nixpkgs.mkShell {
  buildInputs = with nixpkgs; [
    zlib
    pkgs.haskell.packages.${compiler}.ghc
  ];
}
