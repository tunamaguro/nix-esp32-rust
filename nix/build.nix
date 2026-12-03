{
  lib,
  pkgs,
  crane,
  rustToolchainFor,
  xtensa-esp-elf,
  espflash,
  profile ? "release",
  # Flash size written into the image header. ESP32-PICO-V3-02 has 8MB flash.
  flashSize ? "8mb",
}:
let
  craneLib = crane.overrideToolchain rustToolchainFor;
  rustToolchain = rustToolchainFor pkgs;
  root = ../.;

  # The target is configured in .cargo/config.toml; derive the chip name from
  # it so that it only needs to be changed in one place.
  target = (lib.importTOML ../.cargo/config.toml).build.target;
  chip = lib.removeSuffix "-none-elf" (lib.removePrefix "xtensa-" target);

  src = lib.fileset.toSource {
    inherit root;
    fileset = lib.fileset.unions [
      (craneLib.fileset.commonCargoSources root)
      ../.cargo/esp-config.toml
      ../.clippy.toml
    ];
  };

  commonArgs = {
    inherit src;
    strictDeps = true;

    # `-Z build-std` (set in .cargo/config.toml) also compiles std's own
    # dependencies, so vendor them together with ours.
    cargoVendorDir = craneLib.vendorMultipleCargoDeps {
      inherit (craneLib.findCargoFiles src) cargoConfigs;
      cargoLockList = [
        ../Cargo.lock
        rustToolchain.passthru.stdCargoLock
      ];
    };

    buildInputs = [ ];
    # rustc links Xtensa binaries with `xtensa-<chip>-elf-gcc`.
    nativeBuildInputs = [ xtensa-esp-elf ];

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
    postFixup = ''
      espflash save-image --chip ${chip} --flash-size ${flashSize} --merge \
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
        ;
    };

    meta = { inherit mainProgram; };
  }
)
