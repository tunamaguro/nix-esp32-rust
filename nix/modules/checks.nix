{ inputs, ... }:
{
  perSystem =
    { config, ... }:
    let
      # Reuse the release package's dependency artifacts so that `nix flake
      # check` does not build a second set (std included) for another profile.
      package = config.packages.release;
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
          # cargo-deny resolves the build-std dependencies as well.
          inherit (commonArgs) cargoVendorDir;
        };
      };
    };
}
