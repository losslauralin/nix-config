# lossilk.desktop._.apps._.obs-studio —— OBS Studio (游戏录像 + 直播推流)。
#
# 走 NixOS 的 `programs.obs-studio`, 而不是像 apps._.bottles / _.hmcl 那样只写
# homeManager: 该模块做的不是"装一个包", 而是把 `plugins` 过一遍 `pkgs.wrapOBS`
# —— obs-studio 与插件的 symlinkJoin, 并写死 OBS_PLUGINS_PATH / OBS_PLUGINS_DATA_PATH。
# 裸装 pkgs.obs-studio 时插件对 OBS 不可见; join 后的 $out/bin 同时带出插件的可执行
# 文件, `obs-gamecapture` 就是这么上 PATH 的。手搓 wrapOBS 能等价, 但那是在复制上游模块。
#
# 采集路径 (OBS 在 Wayland 下只有这几条, 前提不在本文件):
#   - 屏幕 / 窗口采集 = xdg-desktop-portal 的 ScreenCast。后端由
#     `desktop._.platform._.portal` + Umbriel 的 programs.umbriel 接线提供:
#     /etc/xdg/xdg-desktop-portal/umbriel-portals.conf 是 `default=umbriel;gtk`,
#     而桌面专属配置优先于通用 portals.conf (那份 `default=gtk` 对 umbriel 会话不生效)。
#     实测 (会话 XDG_CURRENT_DESKTOP=umbriel): portal 导出 ScreenCast,
#     AvailableSourceTypes=3 (显示器+窗口), AvailableCursorModes=7。
#   - 游戏本身走 obs-vkcapture: 以 Vulkan/OpenGL implicit layer 直接注入游戏进程,
#     不经合成器、少一次 readback, 单张 RTX 4060 上比屏幕采集划算。
#     用法: Steam 启动项 `obs-gamecapture %command%`, 或 `OBS_VKCAPTURE=1 <游戏>`。
#     它同时带 32 位 Vulkan layer (obs-vkcapture32), 32 位 Wine 游戏也能抓。
#
# 编码 / 闭包: nixpkgs 的 obs-studio 已链入 nv-codec-headers-12 (NVENC)、PipeWire
# (ENABLE_PIPEWIRE) 和 wayland/qtwayland, 并默认开浏览器源 (ENABLE_BROWSER, CEF) ——
# 弹幕/网页叠加可用的原因, 代价是闭包不小。本机驱动 595.99.02, 满足 NVENC 要求。
#
# 直播: OBS 里用「自定义流媒体服务器」填平台给的 rtmp(s) 地址 + 串流密钥, 不需要额外包。
#
# 刻意不做的两件事:
#   - enableVirtualCamera 保持默认关: 那是"把 OBS 画面当摄像头喂给其它程序", 要
#     v4l2loopback 内核模块 + modprobe 参数 (+ polkit), 与录屏/推流无关。
#   - OBS 自身的全局热键在本机不可用: portal 没导出 GlobalShortcuts 接口 (实测接口列表
#     里没有), 热键只在 OBS 窗口聚焦时生效。"全局一键开始/停止"若要, 得走 obs-websocket
#     加 CLI, 那是另一件事, 未做。
_: {
  lossilk.desktop._.apps._.obs-studio.nixos = {pkgs, ...}: {
    programs.obs-studio = {
      enable = true;
      plugins = [
        pkgs.obs-studio-plugins.obs-vkcapture
      ];
    };
  };
}
