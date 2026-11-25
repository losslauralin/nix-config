# lossilk.home-manager 负责 Home Manager 自身的基础策略，而非具体用户应用配置。
# 每周自动清理旧 generation，防止其持续累积占满 /nix/store。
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
