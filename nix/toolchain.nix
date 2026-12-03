{ inputs, ... }:
pkgs: esp:
let
  inherit (pkgs) lib;

  # The target in .cargo/config.toml decides which toolchain is used.
  target = (lib.importTOML ../.cargo/config.toml).build.target;
  arch =
    if lib.hasPrefix "xtensa-" target then
      "xtensa"
    else if lib.hasPrefix "riscv32" target then
      "riscv"
    else
      throw "unsupported target in .cargo/config.toml: ${target}";

  toolchains = {
    # ESP32 / ESP32-S2 / ESP32-S3: Espressif's Rust fork (the `esp` channel in
    # rust-toolchain.toml), linked with Espressif's GCC. There is no prebuilt
    # std for these targets, so it is built with `-Z build-std`.
    xtensa = {
      rustToolchainFor = _: esp.rust-xtensa;
      linkerInputs = [ esp.xtensa-esp-elf ];
      inherit (esp.rust-xtensa.passthru) stdCargoLock;
    };

    # ESP32-C* / H* / P*: upstream Rust as pinned by rust-toolchain.toml
    # (channel + target), linked with rustc's bundled rust-lld. The target's
    # prebuilt std is used.
    riscv = {
      rustToolchainFor =
        p: (inputs.rust-overlay.lib.mkRustBin { } p).fromRustupToolchainFile ../rust-toolchain.toml;
      linkerInputs = [ ];
      stdCargoLock = null;
    };
  };
in
pkgs.callPackage ./build.nix (
  {
    crane = inputs.crane.mkLib pkgs;
    inherit target arch;
  }
  // toolchains.${arch}
)
