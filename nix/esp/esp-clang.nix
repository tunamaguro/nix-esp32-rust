# Espressif's LLVM/Clang fork with Xtensa support (espressif/llvm-project),
# as installed by `espup install`.
#
# rustc already embeds its own Xtensa-capable LLVM, so this is NOT needed to
# build esp-hal (no_std) projects. It is only for crates that run bindgen /
# compile C for the chip, which need `LIBCLANG_PATH` pointing at the libclang
# from this package.
#
# By default only libclang is installed (like `espup install`). Override with
# `extended = true` to also get the clang / lld binaries (like
# `espup install --extended-llvm`).
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  zlib,
  zstd,
  libxml2,
  ncurses,
  source,
  extended ? false,
}:
let
  hostSource =
    source.hosts.${stdenv.hostPlatform.system}
      or (throw "esp-clang: unsupported system ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation (finalAttrs: {
  pname = "esp-clang" + lib.optionalString extended "-extended";
  inherit (source) version;

  # Both tarballs unpack into `esp-clang/`; the full one does not contain
  # libclang, so `extended` needs both.
  srcs = [ (fetchurl hostSource.libs) ] ++ lib.optional extended (fetchurl hostSource.full);
  sourceRoot = "esp-clang";

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ autoPatchelfHook ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    stdenv.cc.cc.lib
    zlib
    zstd
    libxml2
    ncurses
  ];

  dontConfigure = true;
  dontBuild = true;
  # Contains target runtime libraries for Xtensa / RISC-V.
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r . $out
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    test -e $out/lib/libclang.so || test -e $out/lib/libclang.dylib
  ''
  + lib.optionalString extended ''
    $out/bin/clang -print-targets | grep -q xtensa
  '';

  passthru = {
    inherit extended;
    # Value for LIBCLANG_PATH (what espup's export-esp.sh sets).
    libclangPath = "${finalAttrs.finalPackage}/lib";
  };

  meta = {
    description = "Espressif LLVM/Clang with Xtensa support (libclang for bindgen)";
    homepage = "https://github.com/espressif/llvm-project";
    license = with lib.licenses; [
      asl20
      llvm-exception
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = builtins.attrNames source.hosts;
  };
})
