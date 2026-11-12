# Paseo desktop —— Electron 客户端, 从上游 release 的 .deb 打包。
#
# 为什么不用源码构建: 上游 nix/desktop-package.nix 是 buildNpmPackage, 依赖一个
# `paseo-<版本>-npm-deps` 的整包 npm 缓存 FOD —— 2.9 GiB, 而它的键是整棵
# node_modules 树的 hash。上游动任何一个 npm 包, hash 就变, 整个 FOD 换路径,
# 只能全量重下; 二进制缓存协议 (narinfo) 里没有按文件的清单, nix 连"哪些文件
# 已经有了"都判断不了。上游自己在那个文件里把这条写成 "refetches the entire
# registry"。而它每个 release 都发 Linux 预编译产物, amd64 的 .deb 只有 136 MB
# 且自带 electron 与全部原生模块。
#
# 选 .deb 而不是 AppImage / tar.gz: dpkg-deb 一步解开, 且自带 XDG 的 .desktop
# 与 hicolor 图标, 不用自己拼一份 (同 piliplus)。
#
# 上游 deb 的 postinst 做两件 Nix 里做不到、也不需要的事: 把 chrome-sandbox
# 设成 4755 setuid, 装 AppArmor profile。前者由上游 launcher
# (`opt/Paseo/Paseo`) 自己兜底 —— 它探测 user namespace 与 SUID helper, 两者
# 都不可用时自己加 `--no-sandbox` 并在 stderr 打印原因。所以这里不加任何
# chromium flag, 也别在 wrapper 上补: Electron 只解析 app 路径之前的 switch。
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
  util-linux,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "paseo-desktop";
  version = "0.15.4";

  src = fetchurl {
    # tag 带 v 前缀, 文件名里没有: 升版本时以 skill 的方式确认 asset 名,
    #   gh release view v<版本> --repo getpaseo/paseo --json assets --jq '.assets[].name'
    url = "https://github.com/getpaseo/paseo/releases/download/v${finalAttrs.version}/Paseo-${finalAttrs.version}-amd64.deb";
    hash = "sha256-u2ObUjBWzr8gSy4AxjxHvD6uYe/CLRz7La2MacrNGU0=";
  };

  nativeBuildInputs = [
    # dpkg-deb 处理 control/data 归档, 且不预设压缩格式 —— 比手写 ar + tar 稳。
    dpkg
    autoPatchelfHook
  ];

  buildInputs = [
    # Paseo.bin 的 NEEDED (readelf -d 逐个查过) 加上运行时 dlopen 的几个。
    # 少一个 autoPatchelf 就直接构建失败, 所以这里是"够用且不虚胖"的集合。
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
    # libudev.so.1
    systemd
    # sherpa-onnx 与 node-pty 等原生模块链到 libstdc++。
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

    # `Paseo` 是上游 launcher, 它 `readlink -f` 自己之后找同目录的 `Paseo.bin`
    # ——所以 $out/bin 放软链就够, 不需要 wrapper, 也不会破坏它那套 sandbox 判断。
    ln -s $out/lib/paseo-desktop/Paseo $out/bin/paseo-desktop

    mkdir -p $out/share/applications $out/share/icons
    cp -r usr/share/icons/hicolor $out/share/icons/
    install -Dm644 usr/share/applications/Paseo.desktop $out/share/applications/Paseo.desktop

    # 上游写的是 Exec=/opt/Paseo/Paseo; 换成裸命令名 —— 随 profile 走, 且不会
    # 变成 dotfile 里那种被 GC 收掉的 store 路径。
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
    # 上游发的预编译产物, 没有可从源码重建的入口 (源码构建要 2.9 GiB 的 npm FOD,
    # 见文件头)。
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    maintainers = [];
    platforms = ["x86_64-linux"];
    mainProgram = "paseo-desktop";
  };
})
