# lossilk.nix._.nh 配置 nh，即 "Yet another Nix CLI helper"。
# nh 依赖 Nix 本身才能运行，因此归入 nix 命名空间，而不是常规 shell 工具所在的 cli 目录。
#
# 模块分为两部分：
#   nixos 部分配置周期性垃圾回收。nixpkgs 的 programs.nh.clean 会生成 systemd unit 执行
#   `nh clean all`，一次性清理系统 profile、所有用户 profile 和孤儿 gcroots，
#   同时默认保留 direnv 的 gcroots。此处不启用 nix.gc，因为 nix.gc 仅清理系统 profile 的
#   旧 generation，无法处理用户侧数据。同时启用两者还会触发 nixpkgs 的互斥警告
#   "use one or the other to avoid conflict"。
#   homeManager 部分安装用户侧的 nh 命令并设置 NH_FLAKE。
#
# 自动回收将保留窗口设为 30d，为无人值守清理留出更长回滚期。手动执行 `just gc` 时使用 7d。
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
