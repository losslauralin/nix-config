{inputs, ...}: {
  flake-file.inputs.sops-nix = {
    url = "github:Mic92/sops-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  lossilk.security._.sops = {
    nixos = {
      imports = [inputs.sops-nix.nixosModules.sops];
      # 不用 SSH host key：本机没有运行 sshd，/etc/ssh/ssh_host_ed25519_key 不存在。
      sops.age.keyFile = "/var/lib/sops-nix/key.txt";
    };

    homeManager = {
      config,
      pkgs,
      ...
    }: {
      imports = [inputs.sops-nix.homeManagerModules.sops];
      home.packages = [pkgs.sops pkgs.age];
      sops.age.keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
    };
  };
}
