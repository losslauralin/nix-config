# lossilk.home-manager 负责 Home Manager 自身的基础策略，而非具体用户应用配置。
# 每周自动清理旧 generation，防止其持续累积占满 /nix/store。
{
  lossilk.home-manager.homeManager = {pkgs, ...}: {
    # home-manager 跟随 master，nixpkgs 跟随 nixos-unstable。
    # HM 的 home.version 是它最近一次 release cut 的版本号（当前 26.11），nixpkgs 报的是 unstable
    # 周期号（27.05），两者必然不等；home-manager 也没有 release-27.05 分支可以对齐。
    # 这条检查只比较 release 号，表达不了 master + unstable 的组合，因此关闭。
    home.enableNixpkgsReleaseCheck = false;

    services.home-manager.autoExpire = {
      enable = true;
      frequency = "weekly";
      store.cleanup = true;
    };

    home.packages = with pkgs; [wget];
  };
}
