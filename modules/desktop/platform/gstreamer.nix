# lossilk.desktop._.platform._.gstreamer 提供 GStreamer 运行时插件。
#
# WebKitGTK 内部使用 GStreamer 处理媒体，启动时会请求 `appsink` 和 `autoaudiosink` 两个 element。
# NixOS 默认只安装了 pipewire 插件 `/run/current-system/sw/lib/gstreamer-1.0/libgstpipewire.so`，缺失插件时会输出以下日志：
#
#   GStreamer element appsink not found. Please install it.
#   GStreamer element autoaudiosink not found. Please install it
#   (WebKitWebProcess:NNN): GLib-GObject-CRITICAL: invalid (NULL) pointer instance
#   (WebKitWebProcess:NNN): g_signal_connect_data: assertion failed
#
# 随后前端无法获取可用的渲染管线。
# 实测表现为 Tauri 应用启动后持续加载或主内容区空白，而后端与前后端 API 通信正常。
# 真机日志确认前端发出前两个请求后便停止，时间点与渲染失败吻合。
# tauri-apps/tauri#4642 记录了该日志组合，并指出需补充 gst-plugins-good。
#
# 两个缺失的 element 分别由以下插件提供，因此需要同时安装 gst-plugins-base 和 gst-plugins-good：
#   - appsink 位于 gst-plugins-base 的 libgstapp.so
#   - autoaudiosink 位于 gst-plugins-good 的 libgstautodetect.so
#
# 缺失插件属于会话级运行时依赖，不属于单个应用。
# 任何使用 WebKitGTK 的应用，包括 obsidian 和 pulse，都会遇到同样的问题。
# 因此该切面放在 platform 下，与 portal.nix 同级共享。
#
# `environment.variables` 使用列表形式。列表类型在模块系统中按拼接合并，追加的路径不会覆盖其他模块写入的值。
# 这种做法与 fcitx5-rime-wanxiang.nix 中的 QT_PLUGIN_PATH 相同。
# GStreamer 的 `GST_PLUGIN_PATH` 采用追加机制，不覆盖系统默认路径，因此不会影响已有的 libgstpipewire.so。
#
# gstreamer 包的默认输出是 `-bin`，只包含 gst-launch 和 gst-inspect 等命令行工具。
# 包含 /lib 插件目录的是 `.out` 输出。只写默认包名会漏掉 libgstcoreelements.so 等核心插件，因此这里分别引用默认输出和 gstreamer.out。
{
  lossilk.desktop._.platform._.gstreamer.nixos = {pkgs, ...}: {
    environment.systemPackages = with pkgs.gst_all_1; [
      gstreamer
      gst-plugins-base
      gst-plugins-good
    ];

    environment.variables.GST_PLUGIN_PATH = with pkgs.gst_all_1; [
      "${gstreamer.out}/lib/gstreamer-1.0"
      "${gst-plugins-base}/lib/gstreamer-1.0"
      "${gst-plugins-good}/lib/gstreamer-1.0"
    ];
  };
}
