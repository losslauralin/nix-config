# Karing 是 Flutter 编写的 Clash/sing-box 桌面客户端，上游只发布预编译产物，
# 这里重打包官方 .deb，避免 AppImage/FHS 运行时绕过本机 Wayland/NVIDIA 与 WebKit 修复。
#
# 上游 .deb 同时带有 GUI（karing）与创建 TUN 所需的 helper（karingService）。
# karing 会在运行时检查同级 karingService 是否为 root 所有并带 setuid，不满足时尝试通过 sudo
# 执行 chown root:root/chmod +sx；NixOS 的 /nix/store 只读且挂载 nosuid，这一步必然失败。
# 因此把真实 helper 放到 libexec，同级路径改为指向 NixOS security.wrappers 生成的
# /run/wrappers/bin/karingService（root 所有且 setuid），由 Nix 侧 declarative 授权 TUN。
{
  lib,
  stdenv,
  callPackage,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  atk,
  cairo,
  curlMinimal,
  fontconfig,
  gdk-pixbuf,
  glib,
  gtk3,
  harfbuzz,
  keybinder3,
  libepoxy,
  libsecret,
  libX11,
  libXi,
  pango,
  wayland,
  zlib,
}: let
  rel = callPackage ../../lib/fetchGitHubRelease.nix {} ./source.json;
in
  stdenv.mkDerivation {
    pname = "karing";
    inherit (rel) version src;

    nativeBuildInputs = [
      dpkg
      autoPatchelfHook
      makeWrapper
    ];

    buildInputs = [
      atk
      cairo
      curlMinimal
      fontconfig
      gdk-pixbuf
      glib
      gtk3
      harfbuzz
      keybinder3
      libepoxy
      libsecret
      libX11
      libXi
      pango
      wayland
      zlib
      (lib.getLib stdenv.cc.cc)
    ];

    # libdartjni.so 是 Android 端 JNI 桥，Linux Flutter embedder 不会加载它，
    # 且 nixpkgs 没有提供其 NEEDED libjvm.so 的轻量运行库；忽略该缺失依赖，与 piliplus 一致。
    autoPatchelfIgnoreMissingDeps = ["libjvm.so"];

    unpackPhase = ''
      runHook preUnpack
      dpkg-deb --extract $src .
      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out/bin $out/libexec/karing $out/share
      cp -r opt/karing $out/share/karing

      # 真实 helper 留给 security.wrappers 引用；原位置在 postFixup 改成 /run/wrappers/bin 的符号链接。
      mv $out/share/karing/karingService $out/libexec/karing/karingService
      cp -r usr/share/applications usr/share/icons $out/share/

      runHook postInstall
    '';

    postFixup = ''
      # 保留上游 $ORIGIN/lib 布局，同时用 wrapper 提供插件目录的 LD_LIBRARY_PATH。
      # /proc/self/exe 仍解析到 share/karing/karing，因此 Karing 查找同级 karingService 的路径不变。
      makeWrapper $out/share/karing/karing $out/bin/karing \
        --prefix LD_LIBRARY_PATH : "$out/share/karing/lib"

      # 上游 isServiceAuthorized 跟随符号链接检查实际文件的 owner root 与 setuid 位。
      # 该路径在运行时指向 NixOS security.wrappers 生成的 /run/wrappers/bin/karingService。
      ln -s /run/wrappers/bin/karingService $out/share/karing/karingService
      ln -s /run/wrappers/bin/karingService $out/bin/karingService
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      test -x $out/bin/karing
      test -f $out/share/karing/data/flutter_assets/AssetManifest.bin
      test "$(readlink $out/share/karing/karingService)" = /run/wrappers/bin/karingService
      test -f $out/share/applications/karing.desktop
      grep -qx 'Exec=karing %U' $out/share/applications/karing.desktop
      runHook postInstallCheck
    '';

    meta = {
      description = "Simple and powerful proxy utility with routing rules for Clash and sing-box";
      homepage = "https://github.com/KaringX/karing";
      inherit (rel) downloadPage changelog;
      license = with lib.licenses; [
        gpl3Plus
        unfree
      ];
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
      maintainers = [];
      platforms = ["x86_64-linux"];
      mainProgram = "karing";
    };
  }
