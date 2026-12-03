{ inputs, ... }:
{
  imports = [
    inputs.flake-parts.flakeModules.partitions
  ];

  partitionedAttrs = {
    apps = "dev";
    checks = "dev";
    devShells = "dev";
    formatter = "dev";
  };

  partitions.dev = {
    extraInputsFlake = ../dev;

    module =
      { inputs, ... }:
      {
        imports = [
          inputs.treefmt-nix.flakeModule
          ./apps.nix
          ./formatter.nix
          ./checks.nix
          ./devshells.nix
        ];
      };
  };
}
