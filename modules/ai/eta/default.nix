# lossilk.ai._.eta —— eta 一整套: host 服务 + 桌面客户端。
#
# 挂 ai._.eta 就两者都装; 没有 enable 开关, 想只要一半就单独 include 子切面。
# 这里只做挂接, 逻辑在 host.nix / desktop.nix。
{lossilk, ...}: {
  lossilk.ai._.eta.includes = [
    lossilk.ai._.eta._.host
    lossilk.ai._.eta._.desktop
  ];
}
