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
# 必须设置 `cudaSupport = true`，否则编码器列表中不会出现 NVENC，只剩下 x264。
# 未开启该选项时，日志会输出以下错误：
#     [NVENC] Test process failed: nvenc_lib
#     NVENC not supported
#     Failed to initialize module 'obs-nvenc.so'
# 这表示 NVENC 能力检测失败，OBS 只能使用 CPU 编码。
#
# OBS 在独立子进程中执行 NVENC 能力检测，对应代码位于 plugins/obs-nvenc/nvenc-helpers.c 中的 `os_get_executable_path_ptr("obs-nvenc-test")`。
# 位于 $out/bin 下的该二进制会调用 `dlopen("libnvidia-encode.so.1")`。
# nixpkgs 的 postFixup 仅对 `$out/lib/lib*.so` 和 `$out/lib/obs-plugins/*.so` 调用了 addDriverRunpath，未覆盖 $out/bin。
# NixOS 没有全局 ldconfig 提供驱动目录，因此子进程无法找到 /run/opengl-driver/lib。
# 直接运行系统中的该二进制，实测报错 "Cannot load libnvidia-encode.so.1"。
# 手动设置 LD_LIBRARY_PATH 后输出 `driver_ver=595.99.02 nvenc_ver=13.0 Ada nvenc_supported=true`，说明硬件与驱动均正常。
#
# 选择 `cudaSupport = true` 是因为该包的 nativeBuildInputs 包含 `optional cudaSupport autoAddDriverRunpath`。
# 开启该选项会为包内所有 ELF 文件补充驱动 runpath，包括 bin/obs-nvenc-test，这也是 NixOS Wiki 与 NixOS 论坛给出的标准做法。
# 该开关在此包中不会引入 CUDA 工具链，因为 cudaSupport 在 default.nix 中仅出现在参数声明和第 127 行。
# 这一做法的代价是修改构建参数后会无法命中官方二进制缓存，obs-studio 需要本地编译，且每次更新 nixpkgs 后都要重新编译。
# 检查过上游 master 尚未修改 postFixup 的 glob，待上游覆盖 bin/ 后即可删除此覆盖项。
# 不要改用 symlinkJoin 和 patchelf 手动修补单个二进制。
# 手动修补需要自行维护可执行位、安装位置以及环境变量与 runpath 的差异，且上游调整安装布局后会静默失效。
# 应使用上游构建开关而非外部修补。
#
# 直播时在 OBS 中选择 "自定义流媒体服务器"，填写平台提供的 rtmp 或 rtmps 地址和串流密钥即可，无需额外软件包。
#
# 以下两项功能刻意不启用：
#   - enableVirtualCamera 保持默认关闭。
#     该功能用于将 OBS 画面作为虚拟摄像头提供给其他程序，需要 v4l2loopback 内核模块、modprobe 参数以及 polkit，与录屏和推流无关。
#   - OBS 自身的全局热键在本机不可用，因为实测 portal 接口列表未导出 GlobalShortcuts 接口，热键仅在 OBS 窗口聚焦时生效。
#     如需全局一键开始或停止录制，需要另行通过 obs-websocket 和 CLI 实现，此处未配置。
_: {
  lossilk.desktop._.apps._.obs-studio.nixos = {pkgs, ...}: {
    programs.obs-studio = {
      enable = true;
      # 开启 cudaSupport 以启用 NVENC 硬件编码器，原因见文件顶部说明。
      package = pkgs.obs-studio.override {cudaSupport = true;};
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
