# List available recipes.
default:
    @just --list

# Lint GitHub Actions workflows.
lint-workflows:
    actionlint

# Run the flake check for the unprefixed _site layout and feed URLs.
check-site-layout:
    nix build --no-link --print-build-logs ".#checks.$(nix eval --impure --raw --expr builtins.currentSystem).site-layout"
