# lossilk.ai._.eta 组合了 eta 的 host 服务和 PWA 桌面入口。
#
# 引入这个切面会同时启用 host 服务和 pwa.nix 定义的桌面条目。
# 这里不提供 enable 开关，只需要其中一部分时可以直接 include 对应的子切面。
# 具体实现分别在 host.nix 和 pwa.nix 中。
#
# 这里不再包含 ._.desktop，即基于 GTK4 和 nsh 的 eta-desktop 客户端。
# 改用 PWA 入口后，它只是另一个连接 8787 端口的窗口，还会在应用启动器中与 PWA 条目重名。
# 切面文件和 pkgs/by-name/eta-desktop 暂时保留，原因见 desktop.nix 头部注释。
{lossilk, ...}: {
  lossilk.ai._.eta.includes = [
    lossilk.ai._.eta._.host
    lossilk.ai._.eta._.pwa
  ];
}
