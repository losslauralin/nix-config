# lossilk.ai._.eta —— eta 一整套: host 服务 + 客户端入口。
#
# 挂 ai._.eta 就 host + PWA 入口 (pwa.nix 的桌面条目) 都上; 没有 enable 开关, 想只
# 要一半就单独 include 子切面。这里只做挂接, 逻辑在 host.nix / pwa.nix。
#
# 不再挂 ._.desktop (eta-desktop, GTK4/nsh 那个客户端): 入口换成 PWA 之后它只是
# 第二个同样连 8787 的窗口, launcher 里还会和 PWA 那条抢同一个名字。切面文件与
# pkgs/by-name/eta-desktop 都留着 —— 为什么不删写在 desktop.nix 的文件头。
{lossilk, ...}: {
  lossilk.ai._.eta.includes = [
    lossilk.ai._.eta._.host
    lossilk.ai._.eta._.pwa
  ];
}
