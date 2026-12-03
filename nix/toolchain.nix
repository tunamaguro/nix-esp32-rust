{ inputs, ... }:
pkgs:
let
  # Xtensa targets need Espressif's Rust fork (the `esp` channel in
  # rust-toolchain.toml), which rust-overlay does not provide.
  rustToolchainFor = p: (import ./esp p).rust-xtensa;
in
pkgs.callPackage ./build.nix {
  crane = inputs.crane.mkLib pkgs;
  inherit rustToolchainFor;
  inherit (import ./esp pkgs) xtensa-esp-elf;
}
