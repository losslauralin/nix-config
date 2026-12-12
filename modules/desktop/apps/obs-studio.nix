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
# NVENC 需要驱动库目录出现在探测子进程的搜索路径里，否则只剩 x264，日志报
#   [NVENC] Test process failed: nvenc_lib
#   NVENC not supported
#   Failed to initialize module 'obs-nvenc.so'
# 该子进程由 nvenc-helpers.c 的 os_get_executable_path_ptr("obs-nvenc-test") 拉起，
# 再 dlopen("libnvidia-encode.so.1")；NixOS 没有全局 ldconfig，nixpkgs 的 addDriverRunpath
# 也只覆盖 lib/，bin/ 下的探测程序没有 /run/opengl-driver/lib 的 RUNPATH。
#
# 不能只修补本包里的 obs-nvenc-test: os_get_executable_path_ptr 读 /proc/self/exe，
# 而 bin/.obs-wrapped 是指向缓存包的软链，实际执行的仍是缓存里未修补的探测程序。
# 这里改为在 bin/obs 启动脚本里设置 LD_LIBRARY_PATH，探测子进程继承该变量后即可加载驱动库。
# 该变量只作用于 OBS 及其子进程，不影响整个会话。
#
# 不用 cudaSupport = true（NixOS Wiki 的做法）: 改了构建参数，官方缓存全部失效，
# 每更新一次 nixpkgs 都要本地重编 obs-studio。这里保留缓存包，只在启动脚本上包一层。
# 上游把 addDriverRunpath 覆盖到 bin/ 后即可删除本节。
#
# 直播时在 OBS 中选择 "自定义流媒体服务器"，填写平台提供的 rtmp 或 rtmps 地址和串流密钥即可，无需额外软件包。
#
# 以下两项功能刻意不启用：
#   - enableVirtualCamera 保持默认关闭。
#     该功能用于将 OBS 画面作为虚拟摄像头提供给其他程序，需要 v4l2loopback 内核模块、modprobe 参数以及 polkit，与录屏和推流无关。
#   - OBS 自身的全局热键在本机不可用，因为实测 portal 接口列表未导出 GlobalShortcuts 接口，热键仅在 OBS 窗口聚焦时生效。
#     如需全局一键开始或停止录制，需要另行通过 obs-websocket 和 CLI 实现，此处未配置。
_: {
  lossilk.desktop._.apps._.obs-studio.nixos = {pkgs, ...}: let
    # NixOS 把驱动库汇到该目录，NVIDIA 驱动的 libnvidia-encode.so.1 也在其中。
    driverLibDir = "/run/opengl-driver/lib";
    obs = pkgs.obs-studio;

    # 在启动脚本上补驱动库路径，其余内容保持缓存里的原样。原因见文件顶部说明。
    obsNvenc =
      pkgs.runCommand "obs-studio-${obs.version}-nvenc" {
        nativeBuildInputs = [pkgs.makeWrapper];
        inherit (obs) meta;
      } ''
        mkdir -p "$out"
        # 只建软链接，不复制内容，缓存中的原包不受影响。
        cp -rs --no-preserve=mode ${obs}/* "$out"/

        # 先补 LD_LIBRARY_PATH，再交给原启动脚本设置 OBS 自身的环境。
        rm -f "$out/bin/obs"
        makeWrapper ${obs}/bin/obs "$out/bin/obs" --prefix LD_LIBRARY_PATH : ${driverLibDir}
      '';
  in {
    programs.obs-studio = {
      enable = true;
      package = obsNvenc;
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
