{
  perSystem =
    { config, pkgs, ... }:
    let
      app = config.packages.release;

      # Xtensa (ESP32 / ESP32-S2 / ESP32-S3) development with esp-hal.
      # Equivalent to what `espup install` provides for no_std targets.
      #
      # `espClang`: Espressif's LLVM fork. Only needed for crates that use
      # bindgen; pass e.g. `config.packages.esp-clang` (libclang only) or
      # `config.packages.esp-clang.override { extended = true; }` (+ clang).
      mkXtensaShell =
        {
          espClang ? null,
        }:
        pkgs.mkShell (
          {
            packages = [
              config.packages.rust-xtensa
              config.packages.xtensa-esp-elf
              pkgs.rust-analyzer
              pkgs.espflash
              config.treefmt.build.wrapper
            ]
            ++ pkgs.lib.optional (espClang != null) espClang;
          }
          // pkgs.lib.optionalAttrs (espClang != null) {
            # Same variables as espup's export-esp.sh.
            env = {
              LIBCLANG_PATH = espClang.libclangPath;
            }
            // pkgs.lib.optionalAttrs espClang.extended {
              CLANG_PATH = "${espClang}/bin/clang";
            };
          }
        );
    in
    {
      devShells.default = app.passthru.craneLib.devShell {
        checks = config.checks;
        inputsFrom = [ app ];
        packages = [
          config.treefmt.build.wrapper
          pkgs.cargo-flamegraph
        ];
      };

      devShells.xtensa = mkXtensaShell { };
      devShells.xtensa-llvm = mkXtensaShell { espClang = config.packages.esp-clang; };
    };
}
