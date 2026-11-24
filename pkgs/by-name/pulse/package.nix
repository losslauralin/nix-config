# Pulse —— 系统活动监视器 (进程 / CPU / 内存 / GPU / 磁盘 / 网络 / 能耗 / 温度; MyGo 框架)。
# 上游源码私有, 只在 egoist/pulse-feedback 发布预编译产物。
# 通用 MyGo 打包不变量 (purego LD_LIBRARY_PATH、仅改解释器、hicolor 图标、installCheck) 见 pkgs/lib/mkMyGoApp.nix。
{
  lib,
  callPackage,
  fetchurl,
  libxtst,
}: let
  mkMyGoApp = callPackage ../../lib/mkMyGoApp.nix {};
in
  mkMyGoApp (finalAttrs: {
    pname = "pulse";
    version = "0.1.31";

    src = fetchurl {
      url = "https://github.com/egoist/pulse-feedback/releases/download/v${finalAttrs.version}/pulse-${finalAttrs.version}-linux-amd64.tar.gz";
      hash = "sha256-KIxQ4ZQLzf1ZvQWbTrfWkZrEuAPoaZ6Eoo/iANBn4hA=";
    };

    # test hooks 用 libXtst.so.6。
    extraLibs = [libxtst];

    # GPU 面板经裸 soname `libnvidia-ml.so.1` dlopen NVML, 仅存在于 /run/opengl-driver/lib。
    withDriverLink = true;

    meta = {
      description = "Activity monitor for processes, CPU, memory, GPU, disk, network and power";
      longDescription = ''
        Pulse 在一个窗口里显示进程、CPU 各核、内存、GPU、磁盘、网络、能耗和温度,
        另有托盘读数。上游只发预编译产物 (源码未公开), 本包重打包其 Linux .tar.gz。
      '';
      homepage = "https://pulse.egoist.dev";
      downloadPage = "https://github.com/egoist/pulse-feedback/releases";
      changelog = "https://github.com/egoist/pulse-feedback/releases/tag/v${finalAttrs.version}";
      license = lib.licenses.unfree;
    };
  })
