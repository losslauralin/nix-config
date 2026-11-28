# CC Switch 是 Tauri + WebKitGTK 写的 AI 编码工具供应商切换器，本包重打包上游 release 的 .deb。
# 不用 AppImage：它需要 FUSE 和 FHS 布局，而 deb 只需 dpkg-deb 解包。
#
# 缩放和后端都交给会话：不设置 GDK_SCALE、GDK_DPI_SCALE 或 GDK_BACKEND。
# 白屏一类的 GPU 故障属于驱动侧，在主机规格里处理，不在这里加变量。
# 上游内置的自更新会经 pkexec 安装 .deb，NixOS 上用不了：请在应用设置里关闭自动更新。
{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  cairo,
  gdk-pixbuf,
  glib,
  gtk3,
  libayatana-appindicator,
  desktop-file-utils,
  libsoup_3,
  openssl,
  webkitgtk_4_1,
  xz,
  gsettings-desktop-schemas,
}: let
  # gsettings-desktop-schemas 只提供编译后的 schema，没有东西链接它，因此不进 buildInputs。
  schemaDirs = lib.concatStringsSep ":" [
    "${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}"
    "${gtk3}/share/gsettings-schemas/${gtk3.name}"
  ];
in
  stdenv.mkDerivation (finalAttrs: {
    pname = "cc-switch";
    version = "4.0.44";

    src = fetchurl {
      url = "https://github.com/farion1231/cc-switch/releases/download/v${finalAttrs.version}/CC-Switch-v${finalAttrs.version}-Linux-x86_64.deb";
      hash = "sha256-hyaxMjnlIEsS6P7+e5WDs05AfSKxcsbrj+h7QigIDGU=";
    };

    nativeBuildInputs = [
      # dpkg-deb 不预设 data.tar 的压缩格式，手写 ar + tar 会把后缀写死。
      dpkg
      autoPatchelfHook
      makeWrapper
    ];

    # 全部是 ELF NEEDED 依赖，由 autoPatchelfHook 修补 interpreter 和 rpath。
    buildInputs = [
      cairo
      gdk-pixbuf
      glib
      gtk3
      libsoup_3
      openssl
      webkitgtk_4_1
      xz
    ];

    unpackPhase = ''
      runHook preUnpack
      dpkg-deb --extract $src .
      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out
      cp -r usr/* $out/

      # 上游文件名含空格，改成不带空格的 id；Exec 和 Icon 断言在构建期，避免装进菜单却启动不了。
      mv "$out/share/applications/CC Switch.desktop" $out/share/applications/cc-switch.desktop
      desktopFile=$out/share/applications/cc-switch.desktop
      grep -qx 'Exec=cc-switch' "$desktopFile"
      grep -qx 'Icon=cc-switch' "$desktopFile"
      test -f $out/share/icons/hicolor/128x128/apps/cc-switch.png

      runHook postInstall
    '';

    postFixup = ''
      # 界面整体缩小、顶部被裁切、大片空白：读不到 org.gnome.desktop.interface 的字体与 DPI，
      # 该 schema 属于 gsettings-desktop-schemas；GTK 对话框一打开就 abort 时缺的是 gtk3 那份。
      # test 在构建期确认目录布局，否则 wrapper 指向空目录，这个修复会静默失效。
      test -d ${gtk3}/share/gsettings-schemas/${gtk3.name}/glib-2.0/schemas
      test -d ${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}/glib-2.0/schemas

      # 托盘库由 libappindicator-sys 按裸 soname dlopen，不在 NEEDED 里。DT_RUNPATH 不参与
      # dlopen，所以 autoPatchelfHook 的 rpath 覆盖不到它，缺了它就 panic 在启动阶段。
      # 深链接注册（x-scheme-handler/ccswitch）要调用 update-desktop-database，它不在 PATH 上时报错。
      wrapProgram $out/bin/cc-switch \
        --prefix PATH : ${lib.makeBinPath [desktop-file-utils]} \
        --prefix XDG_DATA_DIRS : ${schemaDirs} \
        --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [libayatana-appindicator]}
    '';

    meta = {
      description = "Desktop app that switches API providers across AI coding tools";
      homepage = "https://github.com/farion1231/cc-switch";
      downloadPage = "https://github.com/farion1231/cc-switch/releases";
      changelog = "https://github.com/farion1231/cc-switch/releases/tag/v${finalAttrs.version}";
      license = lib.licenses.mit;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      maintainers = [];
      platforms = ["x86_64-linux"];
      mainProgram = "cc-switch";
    };
  })
