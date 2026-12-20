# RimArcho 是 RimWorld 的启动器与 Mod 管理器，上游源码在 https://github.com/ToumanLin/RimArcho。
# 这里重打包上游 release 的 Linux .tar.gz，避免 buildGoModule 每次更新都下载 Go 模块并重新编译源码。
# 发行包内含 archo（静态链接的 TUI/CLI/MCP）、rimarcho（GTK3 + WebKitGTK 4.1 窗口）、
# monitor/ArchoMonitor（Archo Monitor Mod）以及文档和 skills 目录。
# 运行时库与上游 flake.nix 的 buildInputs 一致：gtk3、webkitgtk_4_1、glib-networking、
# gsettings-desktop-schemas、librsvg；上游用 wrapGAppsHook3 生成包装参数。
{
  lib,
  stdenv,
  callPackage,
  autoPatchelfHook,
  makeWrapper,
  wrapGAppsHook3,
  glib-networking,
  gsettings-desktop-schemas,
  gtk3,
  librsvg,
  webkitgtk_4_1,
}: let
  rel = callPackage ../../lib/fetchGitHubRelease.nix {} ./source.json;
in
  stdenv.mkDerivation {
    pname = "rimarcho";
    inherit (rel) version src;

    nativeBuildInputs = [
      autoPatchelfHook
      makeWrapper
      wrapGAppsHook3
    ];

    # 与上游 flake 的 buildInputs 保持一致。archo 是静态链接的 Go 二进制，rimarcho 的
    # NEEDED 依赖由 autoPatchelfHook 修补，传递依赖由 webkitgtk_4_1/gtk3 带入。
    buildInputs = [
      glib-networking
      gsettings-desktop-schemas
      gtk3
      librsvg
      webkitgtk_4_1
    ];

    # 两个程序手动包装，保留它们各自的文件名（RimArcho 通过文件名识别自身进程）。
    dontWrapGApps = true;

    sourceRoot = ".";

    installPhase = ''
      runHook preInstall

      install -Dm755 archo rimarcho -t $out/libexec/rimarcho
      # 与上游 flake 一致，告诉 RimArcho 本安装由 Nix 管理，更新应通过 Nix 进行。
      echo nix > $out/libexec/rimarcho/archo-install-kind

      mkdir -p $out/share/rimarcho/monitor
      cp -a monitor/ArchoMonitor $out/share/rimarcho/monitor/ArchoMonitor
      test -f $out/share/rimarcho/monitor/ArchoMonitor/About/About.xml
      test -f $out/share/rimarcho/monitor/ArchoMonitor/1.5/Assemblies/ArchoMonitor.dll
      test -f $out/share/rimarcho/monitor/ArchoMonitor/1.6/Assemblies/ArchoMonitor.dll
      test -f $out/share/rimarcho/monitor/ArchoMonitor/1.7/Assemblies/ArchoMonitor.dll

      install -Dm644 LICENSE README.md -t $out/share/doc/rimarcho
      cp -a skills $out/share/rimarcho/skills

      # 发行包不带桌面入口和图标；这里采用上游 scripts/appimage 生成的字段，
      # 并配合包内图标让 launcher 从 profile 的 share 目录自动发现。
      install -Dm644 ${./rimarcho.desktop} $out/share/applications/rimarcho.desktop
      install -Dm644 ${./rimarcho.png} $out/share/icons/hicolor/256x256/apps/rimarcho.png

      runHook postInstall
    '';

    postFixup = ''
      for p in rimarcho archo; do
        makeWrapper $out/libexec/rimarcho/$p $out/bin/$p "''${gappsWrapperArgs[@]}"
      done
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      export HOME=$TMPDIR
      $out/bin/archo --version | grep -q '${rel.version}'
      $out/bin/archo help >/dev/null
    '';

    meta = {
      description = "RimWorld launcher and Mod manager";
      homepage = "https://github.com/ToumanLin/RimArcho";
      inherit (rel) downloadPage changelog;
      license = lib.licenses.mit;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      maintainers = [];
      platforms = ["x86_64-linux"];
      mainProgram = "rimarcho";
    };
  }
