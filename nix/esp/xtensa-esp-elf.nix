# Espressif's Xtensa GCC toolchain (espressif/crosstool-NG). rustc uses
# `xtensa-<chip>-elf-gcc` from it as the linker for the Xtensa targets.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  zlib,
  source,
}:
let
  hostSource =
    source.hosts.${stdenv.hostPlatform.system}
      or (throw "xtensa-esp-elf: unsupported system ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation {
  pname = "xtensa-esp-elf";
  inherit (source) version;

  src = fetchurl hostSource;

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ autoPatchelfHook ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    stdenv.cc.cc.lib
    zlib
  ];

  dontConfigure = true;
  dontBuild = true;
  # Target libraries (libgcc, newlib, ...) are Xtensa objects; never strip them
  # with the host strip.
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r . $out
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    for chip in esp32 esp32s2 esp32s3; do
      $out/bin/xtensa-$chip-elf-gcc --version > /dev/null
    done
  '';

  meta = {
    description = "Espressif GCC toolchain for Xtensa (ESP32 / ESP32-S2 / ESP32-S3)";
    homepage = "https://github.com/espressif/crosstool-NG";
    license = lib.licenses.gpl3Plus;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = builtins.attrNames source.hosts;
  };
}
