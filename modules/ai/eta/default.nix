# lossilk.ai._.eta 组合了 eta 的 host 服务、GTK4 桌面客户端和 PWA 桌面入口。
#
# 引入这个切面会同时启用 host 服务、desktop.nix 定义的 eta-desktop 客户端和
# pwa.nix 定义的 PWA 条目。
# 这里不提供 enable 开关，只需要其中一部分时可以直接 include 对应的子切面。
# 具体实现分别在 host.nix、desktop.nix 和 pwa.nix 中。
#
# 两条 launcher 条目的显示名与 desktop id 都不同:
#   * GTK4 客户端沿用上游的 dev.eta.client.desktop，显示名为 Eta。
#   * PWA 条目为 eta.desktop，显示名为 Eta (PWA)。
{lossilk, ...}: {
  lossilk.ai._.eta.includes = [
    lossilk.ai._.eta._.host
    lossilk.ai._.eta._.desktop
    lossilk.ai._.eta._.pwa
  ];
}
