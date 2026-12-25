# 此文件是第三方二进制缓存的唯一声明来源。
# modules/nix/default.nix 引用此文件生成系统级 /etc/nix/nix.conf，modules/flake-parts/flake-file.nix 引用此文件生成 flake.nix 的 nixConfig。
# 集中声明可避免两处缓存配置不一致。
# 文件名前缀 _ 使 import-tree 忽略此文件，仅作为普通 Nix 数据文件被 import。
#
# 第三方缓存优先级设为 30 至 33，排在国内镜像的 10 至 15 和 cache.nixos.org 的 20 之后，避免优先匹配 nixpkgs 路径，各缓存来源如下：
#   - nix-community 对应 https://nix-community.org/cache/。
#   - catppuccin 对应上游 catppuccin.cache.enable 选项，见 modules/desktop/appearance/catppuccin.nix。
#   - numtide 对应 https://cache.numtide.com，该缓存已从 cachix 迁移，不再使用 numtide.cachix.org。
#   - noctalia 仅提供 luciole 的 C++ 和 meson 构建产物，与 file-manager 切面不写 follows 的配置配套使用。
{
  thirdPartySubstituters = [
    "https://nix-community.cachix.org?priority=30"
    "https://catppuccin.cachix.org?priority=31"
    "https://cache.numtide.com?priority=32"
    "https://noctalia.cachix.org?priority=33"
    "https://devenv.cachix.org?priority=34"
  ];

  thirdPartyTrustedPublicKeys = [
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    "catppuccin.cachix.org-1:noG/4HkbhJb+lUAdKrph6LaozJvAeEEZj4N732IysmU="
    "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
    "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
  ];
}
