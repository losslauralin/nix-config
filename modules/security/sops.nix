# 所有切面的密钥解密共享此 sops-nix 配置模块，统一使用 SSH host key /etc/ssh/ssh_host_ed25519_key 解密。
{inputs, ...}: {
  flake-file.inputs.sops-nix = {
    url = "github:Mic92/sops-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  lossilk.security._.sops = {
    nixos = {
      imports = [inputs.sops-nix.nixosModules.sops];
      sops.age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
    };

    homeManager = {
      imports = [inputs.sops-nix.homeManagerModules.sops];
      sops.age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
    };
  };
}
