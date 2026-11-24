# 第三方二进制缓存的单一真源。
# 同时被 modules/nix/default.nix (系统级 /etc/nix/nix.conf) 与
# modules/flake-parts/flake-file.nix (flake.nix 的 nixConfig) 引用, 避免两处漂移。
# 前缀 `_` 使 import-tree 忽略此文件, 仅作为普通 Nix 数据文件 import。
#
# 第三方排在 30-33, 低于国内镜像 (10-15) 与 cache.nixos.org (20), 不抢 nixpkgs 路径:
#   - nix-community: https://nix-community.org/cache/
#   - catppuccin:    上游 `catppuccin.cache.enable` 选项 (modules/desktop/appearance/catppuccin.nix)
#   - numtide:       https://cache.numtide.com (已从 cachix 迁移, 不再是 numtide.cachix.org)
#   - noctalia:      只用于 luciole 的 C++/meson 产物; 与 file-manager 切面不写 follows 成对
{
  thirdPartySubstituters = [
    "https://nix-community.cachix.org?priority=30"
    "https://catppuccin.cachix.org?priority=31"
    "https://cache.numtide.com?priority=32"
    "https://noctalia.cachix.org?priority=33"
  ];

  thirdPartyTrustedPublicKeys = [
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    "catppuccin.cachix.org-1:noG/4HkbhJb+lUAdKrph6LaozJvAeEEZj4N732IysmU="
    "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
  ];
}
