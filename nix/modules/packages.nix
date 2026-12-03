{ inputs, ... }:
{
  perSystem =
    { pkgs, ... }:
    let
      mkPackage = import ../toolchain.nix { inherit inputs; };
      app = mkPackage pkgs;
      release = app.override {
        profile = "release";
        dontStrip = false;
      };

      debug = app.override {
        profile = "dev";
        dontStrip = true;
      };

      esp = import ../esp pkgs;
    in
    {
      packages = {
        default = debug;
        inherit debug release;
        inherit (esp) rust-xtensa xtensa-esp-elf esp-clang;
      };
    };
}
