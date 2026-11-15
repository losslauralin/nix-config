# lossilk.home-manager —— Home Manager 这一层本身 (不是某个 home 内容):
# 每周自动过期旧 generation, 避免 generations 无限增长撑爆 /nix/store。
{
  lossilk.home-manager.homeManager = {pkgs, ...}: {
    services.home-manager.autoExpire = {
      enable = true;
      frequency = "weekly";
      store.cleanup = true;
    };

    home.packages = with pkgs; [wget];
  };
}
