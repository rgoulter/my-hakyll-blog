{
  nixpkgs ? import <nixpkgs> {},
  compiler ? "ghc910",
}:
nixpkgs.mkShell {
  buildInputs = with nixpkgs; [
    zlib
    pkgs.haskell.packages.${compiler}.ghc
  ];

  HAKYLL_PROVIDER_DIRECTORY = "provider-example.com";
}
