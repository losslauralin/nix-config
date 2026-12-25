{
  lossilk.dev._.lang._.nix.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.nixd
      pkgs.nix-init
      pkgs.nix-inspect
      pkgs.nix-output-monitor
      pkgs.nix-tree
      pkgs.nix-update
      pkgs.nurl
      pkgs.statix
    ];
  };
}
