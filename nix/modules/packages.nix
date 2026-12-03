{ inputs, ... }:
{
  perSystem =
    { pkgs, ... }:
    let
      esp = import ../esp pkgs;

      mkPackage = import ../toolchain.nix { inherit inputs; };
      app = mkPackage pkgs esp;
      release = app.override { profile = "release"; };
      debug = app.override { profile = "dev"; };
    in
    {
      packages = {
        default = release;
        inherit debug release;
        inherit (esp) rust-xtensa xtensa-esp-elf esp-clang;
      };
    };
}
