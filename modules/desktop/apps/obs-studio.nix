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
# 编码: nixpkgs 的 obs-studio 已链入 nv-codec-headers-12 (NVENC)、PipeWire
# (ENABLE_PIPEWIRE) 和 wayland/qtwayland, 并默认开浏览器源 (ENABLE_BROWSER, CEF) ——
# 弹幕/网页叠加可用的原因, 代价是闭包不小。本机驱动 595.99.02, 满足 NVENC 要求。
#
# ---------------------------------------------------------------------------
# cudaSupport = true: 否则 NVENC 整个不出现 (编码器列表只剩 x264)
# ---------------------------------------------------------------------------
# 症状: 日志里
#     [NVENC] Test process failed: nvenc_lib
#     NVENC not supported
#     Failed to initialize module 'obs-nvenc.so'
# 即有能力检测失败, 于是只能拿 CPU 编码。
#
# 原因: OBS 把 NVENC 能力检测放到**独立子进程**里做
# (plugins/obs-nvenc/nvenc-helpers.c: os_get_executable_path_ptr("obs-nvenc-test")),
# 那个 $out/bin 下的二进制 dlopen("libnvidia-encode.so.1")。而 nixpkgs 的 postFixup
# 只用 addDriverRunpath 处理了 `$out/lib/lib*.so` 与 `$out/lib/obs-plugins/*.so`,
# 两个 glob 都够不着 $out/bin; NixOS 又没有全局 ldconfig 提供驱动目录, 所以子进程
# 找不到 /run/opengl-driver/lib。实测 (直接跑系统里那个二进制): 现状报
# "Cannot load libnvidia-encode.so.1", 手工补上 LD_LIBRARY_PATH 就得到
# driver_ver=595.99.02 nvenc_ver=13.0 Ada nvenc_supported=true —— 硬件驱动都正常。
#
# 为什么是 cudaSupport 而不是别的: 该包的 nativeBuildInputs 里有一句
# `optional cudaSupport autoAddDriverRunpath`, 开了它就会给包内**所有** ELF 补上
# 驱动 runpath (包括 bin/obs-nvenc-test)。这是 NixOS Wiki 与论坛给出的标准做法。
# 注意这个开关在本包里**只**影响那一行 —— 不拉 CUDA 工具链,cudaSupport 在
# default.nix 里只出现在参数声明和第 127 行。
# 代价: 改了构建参数就不在官方 cache 里, obs-studio 要本地编译一次, 且每次
# nixpkgs 更新后会再编一次。上游把 postFixup 的 glob 覆盖到 bin/ 之后 (检查过
# master 仍未改), 这一行就可以删。
# 不要改成手焊 symlinkJoin + patchelf 只补那一个二进制 —— 看着省一次重编, 但比
# 上游开关更难懂、更容易坏 (可执行位、安装位置、env 与 runpath 的差别都要自己担),
# 而且上游一改安装布局就静默失效。要绕也绕在那个开关上, 不要绕在包上。
#
# 直播: OBS 里用「自定义流媒体服务器」填平台给的 rtmp(s) 地址 + 串流密钥, 不需要额外包。
#
# 刻意不做的两件事:
#   - enableVirtualCamera 保持默认关: 那是"把 OBS 画面当摄像头喂给其它程序", 要
#     v4l2loopback 内核模块 + modprobe 参数 (+ polkit), 与录屏/推流无关。
#   - OBS 自身的全局热键在本机不可用: portal 没导出 GlobalShortcuts 接口 (实测接口列表
#     里没有), 热键只在 OBS 窗口聚焦时生效。"全局一键开始/停止"若要, 得走 obs-websocket
#     加 CLI, 那是另一件事, 未做。
{inputs, ...}: {
  lossilk.desktop._.apps._.obs-studio.nixos = {pkgs, ...}: {
    programs.obs-studio = {
      enable = true;
      # 见文件头「cudaSupport」: 这一句是 NVENC 能不能出现在编码器列表里的开关。
      package = pkgs.obs-studio.override {cudaSupport = true;};
      plugins = [
        pkgs.obs-studio-plugins.obs-vkcapture
        # B 站直播插件 (来自 inputs.nixkits, 见 flake.nix)。菜单栏「Bilibili直播」
        # → 扫码登录 / 更新直播间信息 / 开始直播 → 弹窗给 RTMP 地址 + 推流码。
        # 不用它自带的 nixosModules.obs-bilibili-stream: 那个模块整个内容就是
        # `programs.obs-studio.plugins = [ pkgs.obs-bilibili-stream ]` 这一行。
        pkgs.obs-bilibili-stream
      ];
    };

    # 与 dev._.lang._.rust 同一个写法: 第三方包只经 overlay 进来, 不铺到
    # flake-parts 的 perSystem pkgs (那个只供 formatter/git-hooks 等用)。
    # nixkits 的 overlays.default 只新增属性, 不覆盖 nixpkgs 里的包。
    nixpkgs.overlays = [inputs.nixkits.overlays.default];
  };
}
