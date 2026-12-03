{ inputs, ... }:
{
  perSystem =
    { config, ... }:
    let
      package = config.packages.debug;
      inherit (package.passthru) commonArgs cargoArtifacts craneLib;
      src = commonArgs.src;
      checkArgs = commonArgs // {
        inherit cargoArtifacts;
      };
    in
    {
      checks = {
        build = config.packages.default;

        # No `--all-targets`: the bare-metal target has no test harness.
        clippy = craneLib.cargoClippy (
          checkArgs
          // {
            cargoClippyExtraArgs = "-- --deny warnings";
          }
        );

        audit = craneLib.cargoAudit {
          inherit src;
          advisory-db = inputs.advisory-db;
        };

        deny = craneLib.cargoDeny {
          inherit src;
        };
      };
    };
}
