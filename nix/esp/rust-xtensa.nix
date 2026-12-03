# Espressif's fork of the Rust toolchain (esp-rs/rust-build), i.e. the `esp`
# toolchain that `espup install` sets up. Required for Xtensa targets
# (ESP32 / ESP32-S2 / ESP32-S3), which upstream rustc does not support.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  zlib,
  source,
  # Copy of lib/rustlib/src/rust/library/Cargo.lock, see ./update.sh.
  stdCargoLock,
}:
let
  hostSource =
    source.hosts.${stdenv.hostPlatform.system}
      or (throw "rust-xtensa: unsupported system ${stdenv.hostPlatform.system}");
  hostTriple = stdenv.hostPlatform.rust.rustcTarget;
in
stdenv.mkDerivation {
  pname = "rust-xtensa";
  inherit (source) version;

  srcs = [
    (fetchurl hostSource)
    (fetchurl source.rust-src)
  ];
  sourceRoot = ".";

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ autoPatchelfHook ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    stdenv.cc.cc.lib
    zlib
  ];

  dontConfigure = true;
  dontBuild = true;
  # The sysroot contains prebuilt rlibs; stripping would corrupt them.
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    patchShebangs rust-*/install.sh

    # Docs are skipped to keep the closure small.
    rust-nightly-${hostTriple}/install.sh \
      --prefix=$out \
      --disable-ldconfig \
      --components=rustc,cargo,rust-std-${hostTriple},rustfmt-preview,clippy-preview

    # Needed by `-Z build-std`; there is no prebuilt std for the Xtensa targets.
    rust-src-nightly/install.sh \
      --prefix=$out \
      --disable-ldconfig

    rm -f $out/lib/rustlib/{components,install.log,manifest-*,rust-installer-version,uninstall.sh}

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    $out/bin/rustc --print target-list | grep -qx xtensa-esp32-none-elf
    if ! cmp -s ${stdCargoLock} $out/lib/rustlib/src/rust/library/Cargo.lock; then
      echo "nix/esp/std-Cargo.lock does not match rust-src; run update-esp-sources" >&2
      exit 1
    fi
  '';

  passthru = {
    # For crane's vendorMultipleCargoDeps when using `-Z build-std`.
    inherit stdCargoLock;
  };

  meta = {
    description = "Rust toolchain with Xtensa support for ESP32 / ESP32-S2 / ESP32-S3";
    homepage = "https://github.com/esp-rs/rust-build";
    license = with lib.licenses; [
      mit
      asl20
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = builtins.attrNames source.hosts;
    mainProgram = "cargo";
  };
}
