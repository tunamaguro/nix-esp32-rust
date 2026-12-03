{ inputs, ... }:
pkgs: esp:
pkgs.callPackage ./build.nix {
  crane = inputs.crane.mkLib pkgs;
  # Xtensa targets need Espressif's Rust fork (the `esp` channel in
  # rust-toolchain.toml), which rust-overlay does not provide.
  rustToolchainFor = _: esp.rust-xtensa;
  inherit (esp) xtensa-esp-elf;
}
