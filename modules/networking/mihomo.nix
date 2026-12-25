# Install the mihomo proxy core without enabling services.mihomo yet,
# since services.mihomo.configFile is required and holds proxy secrets.
{
  lossilk.networking._.mihomo.nixos = {pkgs, ...}: {
    environment.systemPackages = [pkgs.mihomo];
  };
}
