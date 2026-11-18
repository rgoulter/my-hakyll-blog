# flake.nix, using serokell's template for cabal2nix
# https://github.com/serokell/templates/blob/master/haskell-cabal2nix/flake.nix
{
  description = "static site generator using hakyll";

  inputs = {
    devenv-root = {
      url = "file+file:///dev/null";
      flake = false;
    };
    devenv = {
      url = "github:cachix/devenv";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-parts.url = "github:hercules-ci/flake-parts";
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    systems.url = "github:nix-systems/default";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs @ {
    self,
    devenv-root,
    devenv,
    flake-parts,
    nixpkgs,
    systems,
    treefmt-nix,
  }: let
    # c.f. pkgs/top-level/haskell-packages.nix
    ghcVersion = "910";
  in
    flake-parts.lib.mkFlake {inherit inputs;} {
      systems = import systems;

      imports = [
        devenv.flakeModule
        treefmt-nix.flakeModule
      ];

      perSystem = {
        config,
        pkgs,
        system,
        ...
      }: {
        devenv.shells.default = {pkgs, ...}: {
          devenv.root = let
            devenvRootFileContent = builtins.readFile devenv-root.outPath;
          in
            pkgs.lib.mkIf (devenvRootFileContent != "") devenvRootFileContent;

          # https://github.com/cachix/devenv/issues/528
          containers = pkgs.lib.mkForce {};

          languages.haskell.package = pkgs.haskell.packages.${"ghc" + ghcVersion}.ghc;

          programs.treefmt.package = config.treefmt.build.wrapper;

          imports = [./devenv.nix];
        };

        packages = {
          my-hakyll-blog = self.packages.${system}.default;

          default = pkgs.callPackage ./default.nix {inherit ghcVersion;};
        };

        # Builds provider-example.com in the sandbox and checks the URL contract.
        # The destination is a temp dir inside the build, not the source _site/.
        checks.site-layout =
          pkgs.runCommand "my-hakyll-blog-site-layout" {
            nativeBuildInputs = [
              config.packages.default
              pkgs.python3
            ];
          } ''
            set -eu
            dest="$TMPDIR/site"
            mkdir -p "$dest" "$TMPDIR/store" "$TMPDIR/tmp"
            env \
              HAKYLL_PROVIDER_DIRECTORY=${./provider-example.com} \
              HAKYLL_DESTINATION_DIRECTORY="$dest" \
              HAKYLL_STORE_DIRECTORY="$TMPDIR/store" \
              HAKYLL_TMP_DIRECTORY="$TMPDIR/tmp" \
              HAKYLL_IN_MEMORY_CACHE=false \
              my-hakyll-blog build
            python3 ${./scripts/check_site_layout.py} "$dest"
            mkdir -p "$out"
            touch "$out/ok"
          '';

        treefmt = import ./treefmt.nix;
      };
    };
}
