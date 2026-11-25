# PiliPlus 是基于 Flutter 的 B 站第三方客户端，本包直接重打包上游 release 的 .deb。
#
# 本包不使用源码构建，因为 nixpkgs 和 nixos-unstable 最高只提供 flutter347 3.47.4。
# 上游从 2.1.1 起将 material 库替换为 pub.dev 上的 material_ui fork，共有 497 个文件导入该 fork。
# 该 fork 引用了 StandardBottomSheetState、TabBarState、IndicatorPainter 和 horizontalDragGestureRecognizer 参数等内部符号，这些符号在 3.47.4 中不存在。
# 实测 2.1.4 和 2.1.6.1 在 3.47.4 上各报约 100 个 `Error: Type 'X' not found` 和 `No named parameter` 错误。
# nixpkgs 中的 2.1.0 尚未引入 material_ui，可以正常构建。
# 等 nixpkgs 的 flutter347 高于上游 .fvmrc 指定的版本后，可以改为源码构建。
#
# 上游 .deb 自带 Flutter engine 文件 lib/libflutter_linux_gtk.so 和全部插件 .so。
# 这些文件仅依赖 gtk3、webkit2gtk-4.1、libsoup3、alsa 等系统库，因此 autoPatchelfHook 可以直接修补 interpreter 和 rpath。
# 本包选用 .deb 而非 AppImage，因为 .deb 只需要 ar 和 tar 解包，而 AppImage 需要 FUSE 和 FHS 布局。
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
  version = "2.2.1";

  # asset 文件名无法从 version 推导，版本号后带有 `+<构建号>` 且构建号每次 release 递增。
  # 文件名中的版本段也不保证等于 tag，初次打包时 tag 为 2.1.6.2，文件名却是 `2.1.6+5472`。
  # 升级时必须同时修改 version 和 assetName，实测仅改 version 到 2.2.1 而保留旧文件名会返回 404。
  # nix-update 只会根据 tag 更新 version，无法更新 assetName，因此对本包无效。
  # 升级时先用下面的命令查询 release asset，再把 `sha256:<hex>` 格式的 digest 转为 `sha256-<base64>` 填入 hash，无需下载安装包：
  #   curl -s https://api.github.com/repos/bggRGjQaUbCoE/PiliPlus/releases/latest \
  #     | jq -r '.assets[] | select(.name|test("linux.*amd64\\.deb$")) | "\(.name) \(.size) \(.digest)"'
  assetName = "PiliPlus_linux_2.2.1+5655_amd64.deb";

  src = fetchurl {
    # `%2B` 是文件名中 `+` 的 URL 编码。
    url = "https://github.com/bggRGjQaUbCoE/PiliPlus/releases/download/${finalAttrs.version}/${lib.replaceStrings ["+"] ["%2B"] finalAttrs.assetName}";
    hash = "sha256-j1208T7vDge4/4UElKFjzugUt+uGI7X94+zmgNDwJ+0=";
  };

  nativeBuildInputs = [
    # dpkg-deb 可以解包 .deb 中的 control 和 data 归档，且不预设压缩格式。
    # 手写 `ar x` 和 `tar --zstd` 会写死 zstd，上游改用 data.tar.xz 时会失败。
    dpkg
    autoPatchelfHook
    makeWrapper
  ];

  # 此列表只包含经 readelf -d 确认的 ELF NEEDED 依赖库和运行时 dlopen 的库。
  # 启用 autoPatchelfHook 后缺少任意依赖都会导致构建失败。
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
    # libmedia_kit_native_event_loop.so 和 libmedia_kit_video_plugin.so 依赖 libmpv.so.2。
    # 该 soname 由 mpv-unwrapped 提供，mpv 包本身不再暴露该文件。
    mpv-unwrapped
    pango
    sqlite
    webkitgtk_4_1
    zlib
  ];

  # dpkg-deb 直接解包 payload，不依赖 data.tar 归档的具体压缩后缀。
  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --extract $src .
    runHook postUnpack
  '';

  # lib/libdartjni.so 依赖 libjvm.so，这是 Android 端的 JNI 桥。
  # Flutter Linux embedder 在 Linux 上不会加载该库，nixpkgs 也没有可按需引入的 libjvm。
  # 因此将其加入 autoPatchelfIgnoreMissingDeps 忽略，无需删除文件。
  autoPatchelfIgnoreMissingDeps = ["libjvm.so"];

  installPhase = ''
    runHook preInstall

    mkdir -p $out/opt/piliplus $out/bin
    cp -r opt/PiliPlus/. $out/opt/piliplus/

    # 上游将桌面文件和图标放在 /usr/share，这里按 XDG 标准复制到 $out/share。
    mkdir -p $out/share/applications $out/share/icons
    cp -r usr/share/applications/. $out/share/applications/
    cp -r usr/share/icons/. $out/share/icons/

    # 上游 .desktop 已使用相对命令 `Exec=piliplus %u` 和 `Icon=piliplus`，可直接匹配 $out/bin/piliplus。
    # `StartupWMClass=com.example.piliplus` 与应用的 application_id、运行实例的 SNI Id 和 Title 一致。
    # 该值也是 Flutter Linux 模板的默认标识，因此保留原文件。
    # 不要将 StartupWMClass 改为 piliplus，否则窗口管理器和托盘将无法匹配该 desktop 条目。
    # 下面的断言用于在上游修改这两行时于构建期报错，避免安装失效的 desktop 文件。
    desktopFile=$out/share/applications/com.example.piliplus.desktop
    grep -qx 'Exec=piliplus %u' "$desktopFile"
    grep -qx 'StartupWMClass=com.example.piliplus' "$desktopFile"

    # Flutter engine 和插件 .so 位于 $out/opt/piliplus/lib，二进制文件本身未设置对应的 rpath。
    # 通过 wrapper 将该目录加入 LD_LIBRARY_PATH。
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
    # 上游仅发布预编译产物且当前无法从源码构建，按惯例标注二进制来源。
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    maintainers = [];
    platforms = ["x86_64-linux"];
    mainProgram = "piliplus";
  };
})
