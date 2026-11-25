# Google Chrome 属于 unfree 软件包。全局 allowUnfree 已在 den.default 的 nixos class 中设置，
# Home Manager 通过 useGlobalPkgs 继承该设置，本文件不再重复配置。
#
# Chromium 在 Linux 上检测到 DRM 设备为 nvidia-drm 时会跳过该设备。
# 对应源码在 media/gpu/vaapi/vaapi_wrapper.cc，日志输出 "Should skip nVidia device named"。
# crbug.com/1492880 给出的原因是 "NVIDIA VA-API drivers do not support Chromium and can sometimes cause crashes"，
# 对应的 `VaapiOnNvidiaGPUs` 特性在编译期默认关闭。
# 在单卡 NVIDIA 机器上唯一的 DRM 设备就是 nvidia-drm，跳过后 VA-API 没有可用设备，
# 视频解码全部退回 FFmpeg 软件解码。
# Chrome 在 Linux 上仅支持硬件解码 HEVC，media_options.gni 注明 "Actual decoding must be provided by the platform"。
# 因此缺少 VA-API 时 Chrome 无法解码 HEVC。
# 此时打开 chrome://gpu，Video Acceleration Information 下的 Decoding 表格为空。
# 该页面显示的 "Video Decode: Hardware accelerated" 仅反映 feature gate 状态，不代表实际解码可用。
#
# 该参数仅在 host spec 声明了 `gpu.vaapi` 时启用，缺省不添加任何启动参数。
# 同一个 glue 切面也用于没有 NVIDIA 显卡的 VM host，无条件添加该参数会导致不必要的降级。
#
# 由于上游在 crbug.com/1492880 中说明该特性可能引发崩溃，修改后必须按以下步骤验证:
#   1. 检查 chrome://gpu 中 Video Acceleration Information 下的 Decoding 表格是否出现条目，
#      并确认日志中不再出现 "Should skip nVidia device named: nvidia-drm"，说明设备已启用。
#   2. 播放 HEVC 视频时，检查 chrome://media-internals 中的 decoder 是否为 VaapiVideoDecoder 而非
#      FFmpegVideoDecoder，同时确认 nvidia-smi 中的 decoder 利用率不再恒为 0。
# 如果第一步没有出现条目，先追加 `VaapiIgnoreDriverChecks` 再测试。
# 如果仍然无效，说明当前驱动无法在 Chrome 154 上运行 VA-API，此时需要回退并删除 host spec 中的 gpu.vaapi。
{
  lossilk.desktop._.browsers._.chrome.homeManager = {
    pkgs,
    lib,
    host,
    ...
  }: let
    chromePkg = pkgs.google-chrome.override {
      commandLineArgs = lib.optionalString ((host.gpu.vaapi or null) == "nvidia") "--enable-features=VaapiOnNvidiaGPUs";
    };
  in {
    home.packages = [chromePkg];

    # 浏览器切面自行导出 BROWSER seam，复用上方带 VA-API 覆盖参数的同一份 derivation。
    # 这样可以避免另行引用 pkgs.google-chrome 导致在 store 中重复解包，同时保留 VaapiOnNvidiaGPUs 参数。
    home.sessionVariables.BROWSER = lib.mkDefault (lib.getExe chromePkg);
  };
}
