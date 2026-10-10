# nh —— "Yet another Nix CLI helper"。挂在 nix 底座下 (lossilk.nix._.nh):
# 它必须先有 nix 才谈得上用, 不是 cli shelf 那种 shell 里的 CLI。
#
# 两半:
#   nixos       —— 周期性回收。nixpkgs 的 programs.nh.clean 生成 systemd unit 跑
#                  `nh clean all`: 系统 + 所有用户 profile + 孤儿 gcroots 一次清完
#                  (direnv 的 gcroots 默认保留)。不用 nix.gc —— 它只动系统 profile
#                  的旧 generation, 碰不到用户侧; 且两者同开会触发 nixpkgs 自己的
#                  互斥警告 ("use one or the other to avoid conflict")。
#   homeManager —— 用户侧的 nh 本体与 NH_FLAKE。
#
# 30d 是自动侧的保留窗口: 没人看着, 宽一点。手动 `just gc` 用 7d。
_: {
  lossilk.nix._.nh = {
    nixos = {
      programs.nh.clean = {
        enable = true;
        dates = "weekly";
        extraArgs = "--keep 5 --keep-since 30d";
      };
    };

    homeManager = {
      programs.nh = {
        enable = true;
        flake = "/home/loss/nix-config";
      };
    };
  };
}
