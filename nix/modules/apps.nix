{
  perSystem =
    { config, pkgs, ... }:
    let
      firmware = config.packages.default;
      inherit (firmware.passthru) chip;
    in
    {
      # `nix run .#flash [-- <espflash options>]`
      apps.flash = {
        type = "app";
        program = pkgs.lib.getExe (
          pkgs.writeShellApplication {
            name = "flash";
            runtimeInputs = [ pkgs.espflash ];
            text = ''
              exec espflash flash --chip ${chip} --monitor "$@" ${pkgs.lib.getExe firmware}
            '';
          }
        );
        meta.description = "Flash the firmware with espflash and open the serial monitor";
      };

      apps.update-esp-sources = {
        type = "app";
        program = pkgs.lib.getExe (
          pkgs.writeShellApplication {
            name = "update-esp-sources";
            runtimeInputs = [
              pkgs.coreutils
              pkgs.curl
              pkgs.gnused
              pkgs.gnutar
              pkgs.jq
              pkgs.xz
            ];
            text = builtins.readFile ../esp/update.sh;
          }
        );
        meta.description = "Update nix/esp/sources.json to the latest ESP toolchain releases";
      };
    };
}
