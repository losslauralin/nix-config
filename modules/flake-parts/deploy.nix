{inputs, ...}: {
  flake-file.inputs.deploy-rs = {
    url = "github:serokell/deploy-rs";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake = {
    lib,
    config,
    ...
  }: let
    # Only real, remotely deployable hosts belong here. Deriving this list from
    # nixosConfigurations would also expose VM, installer and test outputs.
    deployableHosts = ["mechrevo-nixos-noctalia"];
  in {
    deploy.nodes = lib.genAttrs deployableHosts (hostname: let
      nixosConfiguration = config.nixosConfigurations.${hostname};
      inherit (nixosConfiguration.config.nixpkgs.hostPlatform) system;
    in {
      inherit hostname;
      fastConnection = false;
      profiles.system = {
        sshUser = "root";
        remoteBuild = true;
        confirmTimeout = 300;
        path = inputs.deploy-rs.lib.${system}.activate.nixos nixosConfiguration;
      };
    });

    # Validate the deploy-rs schema as part of `nix flake check`.
    checks =
      builtins.mapAttrs (
        _system: deployLib: deployLib.deployChecks config.deploy
      )
      inputs.deploy-rs.lib;
  };
}
