{
  perSystem =
    { pkgs, ... }:
    {
      apps.update-esp-sources = {
        type = "app";
        program = pkgs.lib.getExe (
          pkgs.writeShellApplication {
            name = "update-esp-sources";
            runtimeInputs = [
              pkgs.curl
              pkgs.jq
            ];
            text = builtins.readFile ../esp/update.sh;
          }
        );
        meta.description = "Update nix/esp/sources.json to the latest ESP toolchain releases";
      };
    };
}
