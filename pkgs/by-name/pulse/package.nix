# Pulse 是基于 MyGo 框架的系统活动监视器，用于查看进程、CPU、内存、GPU、磁盘、网络、能耗和温度。
# 上游源码未公开，只在 egoist/pulse-feedback 发布预编译产物。
# 通用的 MyGo 打包不变量见 pkgs/lib/mkMyGoApp.nix，涵盖 purego 的 LD_LIBRARY_PATH、仅修补解释器、hicolor 图标和 installCheck。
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

    # test hooks 使用 libXtst.so.6。
    extraLibs = [libxtst];

    # GPU 面板通过裸 soname `libnvidia-ml.so.1` dlopen NVML，该库仅存在于 /run/opengl-driver/lib。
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
