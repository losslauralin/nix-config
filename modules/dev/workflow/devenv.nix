{inputs, ...}: {
  # Intentionally do not set inputs.nixpkgs.follows so devenv stays on its own
  # devenv-nixpkgs/rolling lock, hits devenv.cachix.org, and avoids breaking on
  # root nixpkgs transitions (e.g. libgit2_2).
  flake-file.inputs.devenv.url = "github:cachix/devenv";

  lossilk.dev._.workflow._.devenv.homeManager = {pkgs, ...}: {
    home.packages = [
      inputs.devenv.packages.${pkgs.stdenv.hostPlatform.system}.devenv
    ];
  };
}
