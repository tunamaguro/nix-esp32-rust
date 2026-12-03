{
  lib,
  pkgs,
  crane,
  espflash,
  # From ./toolchain.nix, chosen by the target in .cargo/config.toml.
  target,
  arch,
  rustToolchainFor,
  # Linker used by rustc for the target, if it is not bundled with rustc.
  linkerInputs,
  # Cargo.lock of std, for `-Z build-std`; null when the prebuilt std is used.
  stdCargoLock,
  profile ? "release",
}:
let
  craneLib = crane.overrideToolchain rustToolchainFor;
  rustToolchain = rustToolchainFor pkgs;
  root = ../.;

  # The chip is selected by the chip feature of esp-hal in Cargo.toml (RISC-V
  # target names do not contain it).
  espChips = [
    "esp32"
    "esp32c2"
    "esp32c3"
    "esp32c5"
    "esp32c6"
    "esp32c61"
    "esp32h2"
    "esp32p4"
    "esp32s2"
    "esp32s3"
    "esp32s31"
  ];
  espHalFeatures = (lib.importTOML ../Cargo.toml).dependencies.esp-hal.features or [ ];
  chip =
    let
      chips = lib.intersectLists espChips espHalFeatures;
    in
    if lib.length chips == 1 then
      lib.head chips
    else
      throw "expected exactly one chip feature on esp-hal in Cargo.toml, found: ${toString chips}";

  src = lib.fileset.toSource {
    inherit root;
    fileset = lib.fileset.unions [
      (craneLib.fileset.commonCargoSources root)
    ];
  };

  commonArgs = {
    inherit src;
    strictDeps = true;

    # With `-Z build-std` (Xtensa), std's own dependencies are compiled too,
    # so vendor them together with ours.
    cargoVendorDir = craneLib.vendorMultipleCargoDeps {
      inherit (craneLib.findCargoFiles src) cargoConfigs;
      cargoLockList = [ ../Cargo.lock ] ++ lib.optional (stdCargoLock != null) stdCargoLock;
    };

    buildInputs = [ ];
    nativeBuildInputs = linkerInputs;

    # Firmware cannot run on the build host, and the bare-metal target has no
    # test harness.
    doCheck = false;

    env.CARGO_PROFILE = profile;
  };

  cargoArtifacts = craneLib.buildDepsOnly (
    commonArgs
    // {
      # crane's default `--all-targets` would also build test targets.
      cargoCheckExtraArgs = "";
      # The dummy source keeps .cargo/config.toml, which includes this file.
      extraDummyScript = ''
        cp ${../.cargo/esp-config.toml} $out/.cargo/esp-config.toml
      '';
    }
  );

  mainProgram = (craneLib.crateNameFromCargoToml { inherit src; }).pname;
in
craneLib.buildPackage (
  commonArgs
  // {
    inherit cargoArtifacts;

    nativeBuildInputs = commonArgs.nativeBuildInputs ++ [ espflash ];

    # Host strip does not understand Xtensa ELF, and the debug info is used by
    # `espflash monitor` to decode backtraces.
    dontStrip = true;

    # Not a host executable; nothing for patchelf to do.
    dontPatchELF = true;

    # Also produce a single image (bootloader + partition table + app) that can
    # be written at offset 0x0, e.g. `espflash write-bin 0x0 result/<name>.bin`.
    # This must run after crane rewrites store paths in the ELF (during
    # installPhase), otherwise the image's SHA256 / checksum would be broken.
    # Flash settings (size etc.) come from espflash.toml in the source root,
    # the same file `espflash flash` / `cargo run` read.
    postFixup = ''
      espflash save-image --chip ${chip} --merge \
        $out/bin/${mainProgram} $out/${mainProgram}.bin
    '';

    passthru = {
      inherit
        cargoArtifacts
        commonArgs
        craneLib
        rustToolchain
        chip
        target
        arch
        ;
    };

    meta = { inherit mainProgram; };
  }
)
