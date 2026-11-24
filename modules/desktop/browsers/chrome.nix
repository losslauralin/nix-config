# 注: chrome 是 unfree; 全局 allowUnfree 已在 den.default 的 nixos class 设 (useGlobalPkgs 让 HM 继承), 本文件不重复.
#
# VA-API: Chromium 在 Linux 上发现 DRM 设备是 nvidia-drm 时会直接跳过它
# (media/gpu/vaapi/vaapi_wrapper.cc: "Should skip nVidia device named", crbug.com/1492880
# 的理由是 "NVIDIA VA-API drivers do not support Chromium and can sometimes cause crashes"),
# 对应的 feature `VaapiOnNvidiaGPUs` 编译期默认关闭。单卡 NVIDIA 机器上唯一的 DRM
# 设备就是 nvidia-drm, 跳过后 VA-API 没有设备可用 —— 视频解码全程 ffmpeg 软解。
# HEVC 更彻底: Chrome 在 Linux 只有硬解这一条路 (media_options.gni: "Actual decoding
# must be provided by the platform"), 所以没有 VA-API 时 HEVC 是**完全**解不了,
# chrome://gpu 的 "Video Acceleration Information → Decoding" 表为空即是此症状
# (那页 "Video Decode: Hardware accelerated" 只是 feature gate 的结论, 不反映实测)。
#
# 开关只在写了 `gpu.vaapi` 的机器上开, 事实由 host spec 给, 缺省什么都不加:
# 同一个 glue 切面也上 VM host, 那里没有 NVIDIA, 无条件加只会让它白白降级。
#
# 验证 (改完必须自己看一眼, 官方立场是"会崩", 见上面 crbug):
#   1. chrome://gpu → Video Acceleration Information → Decoding 出现条目;
#      日志里 "Should skip nVidia device named: nvidia-drm" 消失 == 设备被接住了。
#   2. 播放 HEVC 时 chrome://media-internals 的 decoder 是 VaapiVideoDecoder 而非
#      FFmpegVideoDecoder, nvidia-smi 的 decoder 利用率不再恒为 0。
# 若第一步没条目, 先加 `VaapiIgnoreDriverChecks` 再试; 仍不行说明这块驱动在
# Chrome 154 上接不住, 那就整个回退 (删掉 host spec 里的 gpu.vaapi 即可)。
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

    # 由浏览器切面自己导出 BROWSER seam，复用上方带 VA-API override 的同一份 derivation
    # (避免另引 pkgs.google-chrome 在 store 多解包一份并丢掉 VaapiOnNvidiaGPUs)。
    home.sessionVariables.BROWSER = lib.mkDefault (lib.getExe chromePkg);
  };
}
