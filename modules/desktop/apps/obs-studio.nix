# lossilk.desktop._.apps._.obs-studio 配置用于游戏录像和直播推流的 OBS Studio。
#
# 本切面使用 NixOS 的 `programs.obs-studio` 模块，而不像 apps._.pulse 和 apps._.prismlauncher 那样仅使用 homeManager。
# 该模块会调用 `pkgs.wrapOBS` 将 obs-studio 与 `plugins` 通过 symlinkJoin 合并，并设置 OBS_PLUGINS_PATH 和 OBS_PLUGINS_DATA_PATH 环境变量。
# 直接安装 pkgs.obs-studio 会导致 OBS 无法加载插件。
# 合并后的 $out/bin 还会导出插件的可执行文件，使 `obs-gamecapture` 进入 PATH。
# 手动调用 wrapOBS 虽然等价，但会重复上游模块的实现。
#
# OBS 在 Wayland 下使用以下两种采集路径，相关前置服务在其他切面配置：
#   - 屏幕和窗口采集通过 xdg-desktop-portal 的 ScreenCast 接口完成。
#     后端由 `desktop._.platform._.portal` 和 Umbriel 的 programs.umbriel 配置提供。
#     /etc/xdg/xdg-desktop-portal/umbriel-portals.conf 内容为 `default=umbriel;gtk`，桌面专属配置优先于通用的 portals.conf，因此通用的 `default=gtk` 对 umbriel 会话不生效。
#     在 `XDG_CURRENT_DESKTOP=umbriel` 会话中实测，portal 导出了 ScreenCast 接口，AvailableSourceTypes 为 3，支持显示器和窗口，AvailableCursorModes 为 7。
#   - 游戏画面直接通过 obs-vkcapture 采集，以 Vulkan 和 OpenGL implicit layer 方式注入游戏进程。
#     该方式不经过合成器，减少一次 readback，在单张 RTX 4060 上开销低于屏幕采集。
#     在 Steam 启动项中使用 `obs-gamecapture %command%`，或在命令行运行 `OBS_VKCAPTURE=1 <游戏>`。
#     该插件同时包含 32 位 Vulkan layer 即 obs-vkcapture32，支持采集 32 位 Wine 游戏。
#
# nixpkgs 的 obs-studio 已链接支持 NVENC 的 nv-codec-headers-12、启用 ENABLE_PIPEWIRE 的 PipeWire、wayland 和 qtwayland。
# 它还默认开启基于 CEF 的浏览器源 ENABLE_BROWSER，以支持弹幕和网页叠加层，代价是闭包体积较大。
# 本机 NVIDIA 驱动版本为 595.99.02，满足 NVENC 要求。
#
# nixpkgs 的 `obs-studio`（自 commit `68cd8c71`, "obs-studio: clean up and modernise" 起）已在 Linux 下无条件启用 `autoAddDriverRunpath`，
# 官方缓存包自带驱动 runpath，无需再设置已废弃的 `cudaSupport = true` 或在启动脚本里手动补 `LD_LIBRARY_PATH` 即可启用 NVENC。
#
# 直播时在 OBS 中选择 "自定义流媒体服务器"，填写平台提供的 rtmp 或 rtmps 地址和串流密钥即可，无需额外软件包。
#
# 以下两项功能刻意不启用：
#   - enableVirtualCamera 保持默认关闭。
#     该功能用于将 OBS 画面作为虚拟摄像头提供给其他程序，需要 v4l2loopback 内核模块、modprobe 参数以及 polkit，与录屏和推流无关。
#   - OBS 自身的全局热键在本机不可用，因为实测 portal 接口列表未导出 GlobalShortcuts 接口，热键仅在 OBS 窗口聚焦时生效。
#     如需全局一键开始或停止录制，需要另行通过 obs-websocket 和 CLI 实现，此处未配置。
{
  lossilk.desktop._.apps._.obs-studio.nixos = {pkgs, ...}: {
    programs.obs-studio = {
      enable = true;
      plugins = [
        pkgs.obs-studio-plugins.obs-vkcapture
        # B 站直播插件，支持在菜单栏的 "Bilibili直播" 中扫码登录、更新直播间信息并开始直播。
        # 开播后会弹窗显示 RTMP 地址和推流码。
        # 自 2026 年 10 月 20 日起，该插件通过 PR #574725 收录到 nixpkgs 的 obs-studio-plugins 集合，维护者仍为 Kihara777。
        # nixkits 中的自建包和 overlay 已于 2026 年 10 月 21 日删除，因此不再通过 inputs.nixkits 引入。
        pkgs.obs-studio-plugins.obs-bilibili-stream
      ];
    };
  };
}
