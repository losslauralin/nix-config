# Paseo 是自托管 AI coding agent 编排工具，本包从上游发布的桌面 .deb 打包，
# 同时导出桌面客户端（paseo-desktop）、CLI（paseo）与无头 daemon（paseo-server）。
#
# 这里不采用从源码构建，也不把 daemon 拆回 nixpkgs 的 pkgs.paseo：
#   - 上游 monorepo 的 nix/package.nix 依赖一个 2.9 GiB 的整树 npm 缓存 FOD，
#     任一 npm 包改动即触发全量重下。
#   - nixpkgs 里的 pkgs.paseo 长期滞后于上游发布，会导致客户端与服务端协议错位。
#   - 上游每次发布的 .deb（约 136 MB）已内置 Electron、Web UI（resources/app-dist）、
#     预编译好的 node-pty 以及完整的 @getpaseo/server 与 @getpaseo/cli 产物，
#     用 ELECTRON_RUN_AS_NODE=1 即可在无 X11/Wayland 环境下直接运行服务端与 CLI，
#     三端天然同版且零额外构建开销。
#
# 这里选用 .deb 而不是 AppImage 或 tar.gz，因为 dpkg-deb 可直接解包，
# 且包内已包含 XDG .desktop 文件与 hicolor 图标，无需手工组装，处理方式与 piliplus 相同。
#
# 上游 .deb 的 postinst 脚本会执行两项在 Nix 中无法完成也不需要的操作，
# 分别是将 chrome-sandbox 设为 4755 setuid 和安装 AppArmor profile。
# 沙箱回退由上游启动脚本 opt/Paseo/Paseo 自行处理。
# 该脚本会检测 user namespace 与 SUID helper，两者都不可用时自动追加 --no-sandbox 并在 stderr 输出原因。
# 因此这里不添加任何 Chromium 参数，也不通过 wrapper 补充参数，因为 Electron 只解析应用路径之前传入的开关。
{
  lib,
  stdenv,
  callPackage,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  cairo,
  cups,
  dbus,
  expat,
  glib,
  gtk3,
  libgbm,
  libnotify,
  libpulseaudio,
  libsecret,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxrandr,
  nspr,
  nss,
  pango,
  systemd,
}: let
  rel = callPackage ../../lib/fetchGitHubRelease.nix {} ./source.json;
in
  stdenv.mkDerivation {
    pname = "paseo";
    inherit (rel) version src;

    nativeBuildInputs = [
      # dpkg-deb 自动处理 control 和 data 归档且不假设压缩格式，比手写 ar 和 tar 更可靠。
      dpkg
      autoPatchelfHook
      makeWrapper
    ];

    buildInputs = [
      # 以下列表包含经 readelf -d 核对的 Paseo.bin NEEDED 依赖，以及运行时通过 dlopen 加载的库。
      # 缺少任意直接依赖都会导致 autoPatchelf 构建失败，这里仅保留实际需要的库。
      alsa-lib
      at-spi2-atk
      at-spi2-core
      cairo
      cups
      dbus
      expat
      glib
      gtk3
      libgbm
      libnotify
      libpulseaudio
      libsecret
      libx11
      libxcb
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxkbcommon
      libxrandr
      nspr
      nss
      pango
      # 提供 libudev.so.1。
      systemd
      # sherpa-onnx 与 node-pty 等原生模块链接到 libstdc++。
      stdenv.cc.cc.lib
    ];

    # libnotify 只通过 dlopen 加载，ELF 的动态段里没有 NEEDED 记录，
    # autoPatchelfHook 不会仅凭 buildInputs 把它写进 RPATH；
    # 缺少该库时 Electron 的 Notification.isSupported() 返回 false，
    # 客户端会显示「此平台不支持桌面通知」。
    runtimeDependencies = [libnotify];

    unpackPhase = ''
      runHook preUnpack
      dpkg-deb --extract $src .
      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out/lib/paseo $out/bin
      cp -r opt/Paseo/. $out/lib/paseo/

      # Paseo 是上游桌面启动脚本，会通过 readlink -f 解析自身路径并查找同目录下的 Paseo.bin。
      # 保持符号链接即可，不会干扰内置的沙箱检测逻辑。
      ln -s $out/lib/paseo/Paseo $out/bin/paseo-desktop

      # resources/bin/paseo 会逐级解析符号链接回溯 resources/，并以 ELECTRON_RUN_AS_NODE=1
      # 通过 node-entrypoint-runner.js 启动包内的 @getpaseo/cli。
      ln -s $out/lib/paseo/resources/bin/paseo $out/bin/paseo

      # systemd 服务需要的无头 daemon（bin/paseo-server）复用同一个 Electron 内核与内置的
      # supervisor-entrypoint.js，传入的参数（如 --no-relay）原样透传。
      makeWrapper $out/lib/paseo/Paseo.bin $out/bin/paseo-server \
        --set ELECTRON_RUN_AS_NODE 1 \
        --set PASEO_NODE_ENV production \
        --add-flags "--disable-warning=DEP0040" \
        --add-flags "$out/lib/paseo/resources/app.asar.unpacked/dist/daemon/node-entrypoint-runner.js" \
        --add-flags "node-script" \
        --add-flags "$out/lib/paseo/resources/app.asar/node_modules/@getpaseo/server/dist/scripts/supervisor-entrypoint.js"

      mkdir -p $out/share/applications $out/share/icons
      cp -r usr/share/icons/hicolor $out/share/icons/
      install -Dm644 usr/share/applications/Paseo.desktop $out/share/applications/Paseo.desktop

      # 上游桌面入口写入了 Exec=/opt/Paseo/Paseo，这里替换为裸命令名。
      # 使用裸命令名后可执行文件随 profile 解析，不会在用户配置文件中残留被垃圾回收清理的 store 路径。
      substituteInPlace $out/share/applications/Paseo.desktop \
        --replace-fail 'Exec=/opt/Paseo/Paseo' 'Exec=paseo-desktop'

      runHook postInstall
    '';

    meta = {
      description = "Paseo desktop app, daemon, and CLI (self-hosted AI coding agent orchestrator)";
      homepage = "https://github.com/getpaseo/paseo";
      inherit (rel) downloadPage changelog;
      license = lib.licenses.asl20;
      # 本包使用上游发布的预编译产物，不从源码构建。
      # 源码构建需要 2.9 GiB 的 npm FOD，详情见文件头。
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      maintainers = [];
      platforms = ["x86_64-linux"];
      mainProgram = "paseo";
    };
  }
