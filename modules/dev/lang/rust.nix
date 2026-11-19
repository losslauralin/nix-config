{inputs, ...}: {
  flake-file.inputs.rust-overlay = {
    url = "github:oxalica/rust-overlay";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  lossilk.dev._.lang._.rust = {
    nixos = {
      nixpkgs.overlays = [
        inputs.rust-overlay.overlays.default
      ];
    };

    homeManager = {pkgs, ...}: {
      home.packages = [
        pkgs.rust-bin.stable.latest.default
      ];
    };
  };
}
