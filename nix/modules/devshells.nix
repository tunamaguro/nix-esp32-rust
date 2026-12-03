{
  perSystem =
    { config, pkgs, ... }:
    let
      app = config.packages.release;

      # Provides the Xtensa Rust toolchain (via crane) and the Xtensa GCC
      # linker (via inputsFrom), i.e. what `espup install` sets up for no_std.
      #
      # `espClang`: Espressif's LLVM fork. Only needed for crates that use
      # bindgen; pass e.g. `config.packages.esp-clang` (libclang only) or
      # `config.packages.esp-clang.override { extended = true; }` (+ clang).
      mkDevShell =
        {
          espClang ? null,
        }:
        app.passthru.craneLib.devShell (
          {
            checks = config.checks;
            inputsFrom = [ app ];
            packages = [
              config.treefmt.build.wrapper
              pkgs.rust-analyzer
              pkgs.espflash
              pkgs.esp-generate
            ]
            ++ pkgs.lib.optional (espClang != null) espClang;
          }
          // pkgs.lib.optionalAttrs (espClang != null) {
            # Same variables as espup's export-esp.sh.
            LIBCLANG_PATH = espClang.libclangPath;
          }
          // pkgs.lib.optionalAttrs (espClang != null && espClang.extended) {
            CLANG_PATH = "${espClang}/bin/clang";
          }
        );
    in
    {
      devShells.default = mkDevShell { };
      devShells.llvm = mkDevShell { espClang = config.packages.esp-clang; };
    };
}
