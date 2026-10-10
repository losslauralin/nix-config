# PiliPlus —— B 站第三方客户端 (Flutter), 从上游 release 的 .deb 打包。
#
# 为什么走 .deb 而不是照 nixpkgs 那样源码构建:
# nixpkgs (连 nixos-unstable) 最高只有 flutter347 = 3.47.4, 而上游从 2.1.1 起把
# material 库换成 pub.dev 上的 `material_ui` fork (497 个文件 import 它), 该 fork
# 引用的 Flutter 框架内部符号 (StandardBottomSheetState / TabBarState /
# IndicatorPainter / horizontalDragGestureRecognizer 参数 等) 在 3.47.4 里不存在,
# 于是 2.1.1 及以后的任何版本在这个 Flutter 上都编不过 (实测 2.1.4 和 2.1.6.1
# 各报约 100 个 `Error: Type 'X' not found` / `No named parameter`), 而 nixpkgs
# 自己那份 2.1.0 (还没有 material_ui) 能正常构建。
# 所以这不是取舍, 是当前输入下源码构建走不通; 解包 .deb + autoPatchelf + 装 XDG
# 文件本身就是 nixpkgs 里标准的打包方式 (参见同仓库本地包 aghub)。
# 等 nixpkgs 的 flutter347 追到上游 .fvmrc 钉的版本之上, 就能换成源码构建。
#
# 上游 .deb 自带 flutter engine (lib/libflutter_linux_gtk.so) 和全部插件 .so,
# 依赖只有系统库 (gtk3 / webkit2gtk-4.1 / libsoup3 / alsa 等), 所以
# autoPatchelfHook 能直接修 interpreter 和 rpath。选 .deb 而不是 AppImage:
# .deb 用 ar+tar 就能解, AppImage 需要 FUSE 和 FHS 布局。
{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  alsa-lib,
  at-spi2-core,
  cairo,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  harfbuzz,
  libepoxy,
  libGL,
  libpulseaudio,
  libx11,
  libxi,
  mpv-unwrapped,
  pango,
  sqlite,
  webkitgtk_4_1,
  zlib,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "piliplus";
  version = "2.1.6.2";

  src = fetchurl {
    # 注意 asset 文件名和 tag 对不上: tag 是 2.1.6.2, 文件名里却是 `2.1.6+5472`
    # (5472 是构建号, 每次 release 递增)。升版本时两个一起改, 不要只改 version。
    # `%2B` 是 `+` 的 URL 编码。查最新 asset 名:
    #   curl -s https://api.github.com/repos/bggRGjQaUbCoE/PiliPlus/releases/latest \
    #     | jq -r '.assets[].name' | grep linux.*deb
    url = "https://github.com/bggRGjQaUbCoE/PiliPlus/releases/download/${finalAttrs.version}/PiliPlus_linux_2.1.6%2B5472_amd64.deb";
    hash = "sha256-GVNGfwUz2oV1740KgTZhsTRtElEyhOaj/J9ayuSn7ks=";
  };

  nativeBuildInputs = [
    # dpkg-deb 处理 .deb 的 control/data 归档, 且不预设压缩格式 —— 比手写
    # `ar x` + `tar --zstd` 稳 (后者写死了 zstd, 上游换成 data.tar.xz 就挂)。
    dpkg
    autoPatchelfHook
    makeWrapper
  ];

  # 只列 ELF 真正 NEEDED 到的库 (readelf -d 逐个查过) 加上运行时 dlopen 的库。
  # 开 autoPatchelf 后缺一个就直接构建失败, 所以这里是「够用且不虚胖」的集合。
  buildInputs = [
    alsa-lib
    at-spi2-core
    cairo
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    harfbuzz
    libepoxy
    libGL
    libpulseaudio
    libx11
    libxi
    # libmedia_kit_native_event_loop.so / libmedia_kit_video_plugin.so 链到
    # libmpv.so.2 —— 由 mpv-unwrapped 提供 (mpv 包本身不再暴露这个 soname)。
    mpv-unwrapped
    pango
    sqlite
    webkitgtk_4_1
    zlib
  ];

  # dpkg-deb 直接解出 payload, 不依赖 data.tar.<压缩> 的具体后缀。
  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --extract $src .
    runHook postUnpack
  '';

  # `lib/libdartjni.so` 链到 libjvm.so, 那是 Android 端的 JNI 桥, Linux 上不会被
  # 加载 (Flutter Linux embedder 不碰它), 且 nixpkgs 没有 libjvm 可按需引入 ——
  # 交给 autoPatchelf 忽略即可, 不用删文件。
  autoPatchelfIgnoreMissingDeps = ["libjvm.so"];

  installPhase = ''
    runHook preInstall

    mkdir -p $out/opt/piliplus $out/bin
    cp -r opt/PiliPlus/. $out/opt/piliplus/

    # 桌面文件与图标按 XDG 标准落到 $out/share, 上游把它们塞在 /usr/share。
    mkdir -p $out/share/applications $out/share/icons
    cp -r usr/share/applications/. $out/share/applications/
    cp -r usr/share/icons/. $out/share/icons/

    # 上游 .desktop 已经写的是 `Exec=piliplus` / `Icon=piliplus` (不是绝对路径),
    # 正好对上 $out/bin/piliplus; `StartupWMClass=com.example.piliplus` 与应用
    # 自己的 app id 一致 (运行中实例的 SNI Id / Title 就是它), 也是 Flutter Linux
    # 模板的 application_id。所以整份照搬。
    # 不要"顺手"把 StartupWMClass 改成 `piliplus`: 那是猜的值, 会让窗口/托盘
    # 找不到这份 desktop 条目。断言这两行是为了上游哪天改了在构建时就报错, 而不是
    # 静默装出一份错的。
    desktopFile=$out/share/applications/com.example.piliplus.desktop
    grep -qx 'Exec=piliplus %u' "$desktopFile"
    grep -qx 'StartupWMClass=com.example.piliplus' "$desktopFile"

    # flutter engine 与插件 .so 都在 $out/opt/piliplus/lib, 二进制不设 rpath
    # 找不到它们; 用 wrapper 补 LD_LIBRARY_PATH。
    makeWrapper $out/opt/piliplus/piliplus $out/bin/piliplus \
      --prefix LD_LIBRARY_PATH : "$out/opt/piliplus/lib"

    runHook postInstall
  '';

  meta = {
    description = "Third-party Bilibili client developed in Flutter";
    homepage = "https://github.com/bggRGjQaUbCoE/PiliPlus";
    downloadPage = "https://github.com/bggRGjQaUbCoE/PiliPlus/releases";
    changelog = "https://github.com/bggRGjQaUbCoE/PiliPlus/releases/tag/${finalAttrs.version}";
    license = lib.licenses.gpl3Plus;
    # 上游只发预编译产物, 没有可从源码重建的构建入口, 按惯例标注。
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    maintainers = [];
    platforms = ["x86_64-linux"];
    mainProgram = "piliplus";
  };
})
