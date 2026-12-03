{ inputs, ... }:
{
  perSystem =
    { pkgs, ... }:
    let
      mkPackage = import ../toolchain.nix { inherit inputs; };
      app = mkPackage pkgs;
      release = app.override { profile = "release"; };
      debug = app.override { profile = "dev"; };

      esp = import ../esp pkgs;
    in
    {
      packages = {
        default = release;
        inherit debug release;
        inherit (esp) rust-xtensa xtensa-esp-elf esp-clang;
      };
    };
}
