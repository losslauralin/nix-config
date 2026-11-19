{inputs, ...}: {
  flake-file.inputs.zen-browser = {
    url = "github:0xc000022070/zen-browser-flake";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.home-manager.follows = "home-manager";
  };

  lossilk.desktop._.browsers._.zen.homeManager = {
    imports = [
      inputs.zen-browser.homeModules.default
    ];

    programs.zen-browser.enable = true;
  };
}
