# Paseo desktop 是 Electron 客户端，从上游发布的 .deb 包重打包而来。
#
# 这里不采用从源码构建。
# 上游 nix/desktop-package.nix 使用 buildNpmPackage，依赖一个 2.9 GiB 的整包 npm 缓存 FOD，
# 命名为 paseo-<version>-npm-deps，其键为整棵 node_modules 树的 hash。
# 上游修改任意一个 npm 包都会改变该 hash 并更换 FOD 路径，触发全量重新下载。
# Nix 二进制缓存的 narinfo 协议不包含按文件的清单，无法判断哪些文件已经存在，
# 上游在该文件中将其描述为 "refetches the entire registry"。
# 相比之下，上游每次发布都提供预编译 Linux 产物，amd64 的 .deb 体积为 136 MB，已内置 Electron 和全部原生模块。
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
  fetchurl,
  dpkg,
  autoPatchelfHook,
  nix-update-script,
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
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "paseo-desktop";
  version = "0.17.4";

  src = fetchurl {
    # tag 带有 v 前缀，文件名不带 v 前缀。
    # 升级版本时按以下命令确认资产名:
    #   gh release view v<版本> --repo getpaseo/paseo --json assets --jq '.assets[].name'
    url = "https://github.com/getpaseo/paseo/releases/download/v${finalAttrs.version}/Paseo-${finalAttrs.version}-amd64.deb";
    hash = "sha256-xy6mvIC25mxUxn6QYPZ1pAv2B92Z8KBOXnw50B0o/Pk=";
  };

  nativeBuildInputs = [
    # dpkg-deb 自动处理 control 和 data 归档且不假设压缩格式，比手写 ar 和 tar 更可靠。
    dpkg
    autoPatchelfHook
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

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --extract $src .
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/paseo-desktop $out/bin
    cp -r opt/Paseo/. $out/lib/paseo-desktop/

    # Paseo 是上游启动脚本，它会通过 readlink -f 解析自身真实路径并查找同目录下的 Paseo.bin。
    # 因此在 $out/bin 中创建符号链接即可，不需要 wrapper，也不会干扰脚本内置的沙箱检测逻辑。
    ln -s $out/lib/paseo-desktop/Paseo $out/bin/paseo-desktop

    mkdir -p $out/share/applications $out/share/icons
    cp -r usr/share/icons/hicolor $out/share/icons/
    install -Dm644 usr/share/applications/Paseo.desktop $out/share/applications/Paseo.desktop

    # 上游桌面入口写入了 Exec=/opt/Paseo/Paseo，这里替换为裸命令名。
    # 使用裸命令名后可执行文件随 profile 解析，不会在用户配置文件中残留被垃圾回收清理的 store 路径。
    substituteInPlace $out/share/applications/Paseo.desktop \
      --replace-fail 'Exec=/opt/Paseo/Paseo' 'Exec=paseo-desktop'

    runHook postInstall
  '';

  passthru.updateScript = nix-update-script {};

  meta = {
    description = "Paseo desktop app (Electron client for a self-hosted AI coding agent daemon)";
    homepage = "https://github.com/getpaseo/paseo";
    downloadPage = "https://github.com/getpaseo/paseo/releases";
    changelog = "https://github.com/getpaseo/paseo/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.asl20;
    # 本包使用上游发布的预编译产物，不从源码构建。
    # 源码构建需要 2.9 GiB 的 npm FOD，详情见文件头。
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    maintainers = [];
    platforms = ["x86_64-linux"];
    mainProgram = "paseo-desktop";
  };
})
