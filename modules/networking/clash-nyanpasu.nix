# Install Clash Nyanpasu, the remaining maintained Clash GUI in nixpkgs.
# It is a desktop app; keep the mihomo core aspect for CLI usage and temporary launches.
{
  lossilk.networking._.clash-nyanpasu.nixos = {pkgs, ...}: {
    environment.systemPackages = [pkgs.clash-nyanpasu];
  };
}
