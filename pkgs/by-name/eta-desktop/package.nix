# eta desktop 是桌面客户端，在 GTK4 窗口中运行上游 Web 界面，本身不内置 host。
# 归档中的 nsh 启动器负责查找或下载一个 host，再启动该进程。
# 上游代码位于 https://github.com/0xfe-project/eta 的 apps/client 目录，使用 longbridge/nsh 打包。
#
# 上游 desktop-v* 版本的 Linux 产物只有一种形态，在 docs/release.md 的 "Desktop app" 表中
# 记为 "App directory and desktop entry"，因此这里采用重打包而不是从源码构建。
# 归档目录结构由 nsh 在 crates/nsh-cli/src/package.rs 中的 package_linux 函数按 apps/client/nsh.json 生成，
# 顶层目录名为 nsh.json 指定的 Eta/。
# 根据 tar tzf 对 desktop-v0.1.0-rc.9 归档实测的 20 个条目，主要内容如下:
#
#   Eta/Eta                      GTK4 运行时，即 nsh 的 release runner，属于普通 ELF，上游已经 strip。
#   Eta/nsh/bundle.nshc          编译后的应用包。
#   Eta/nsh/app.json             记录窗口标题与 application id dev.eta.client。
#   Eta/nsh/capabilities.json    权限表，process.execute 中列出了 eta-host，说明启动器负责启动外部 host，自身不是 host。
#   Eta/nsh/assets/...           应用资源文件与自更新通道配置 nsh-updater.json。
#   Eta/nsh/eta-bootstrap        host 启动器，属于 Bun 单文件可执行程序。scripts/nsh-client.ts 通过
#                                bun build --compile 编译 nsh-host-bootstrap.ts 生成该文件。
#                                packages/client-contracts 的 host-launcher.ts 规定 Linux 下的名称为
#                                "eta-bootstrap"，放置在 bundle.nshc 同级目录，运行时通过 ./eta-bootstrap 查找。
#   Eta/dev.eta.client.desktop   桌面入口文件，处理逻辑见 installPhase。
#   Eta/dev.eta.client.png       1024x1024 图标，与 apps/web/public/Eta-Logo.png 内容一致。
#
# 归档内的两个 ELF 文件性质不同，必须分别处理:
#   * Eta 是普通 ELF。经 readelf -d 实测，其 NEEDED 段直接引用 GTK4、WebKitGTK 6.0 和 GStreamer 库，
#     因此需要 patchelf。buildInputs 依据上游 docs/linux.md 中的 Requirements 表列出。
#   * nsh/eta-bootstrap 是 Bun 单文件可执行程序，patchelf 或 strip 都会破坏该文件，
#     实测结果与原因见 pkgs/by-name/eta-host/package.nix 文件头。
#   * 归档中只有这两个 ELF 文件，因此这里关闭 strip 与 autoPatchelfHook，并在 postFixup 中仅对 Eta
#     显式执行一次 autoPatchelf。
#   * 这里不采用先移走启动器再放回的做法，因为执行顺序无法保证。autoPatchelfHook 将钩子注册在
#     postFixupHooks 上，而 stdenv 的 runHook 先执行 postFixup，再执行 postFixupHooks，
#     因此在 postFixup 中放回的文件仍会被自动 patch。
#   * 不 patch 的结果是运行时依赖 programs.nix-ld 提供 ld-linux。本仓库的 modules/system/nix-ld.nix
#     已加入本机 host 的 includes，处理方式与 eta-host 相同。
#
# 发行版附带 nsh 更新器，详见 docs/release.md 的 "The client app's own updates"。
# 该更新器尝试将新版本写入应用目录，由于 Nix store 只读，更新必然停在这一步。
# 升级版本时需要修改 version 和 hash 后重新构建，流程与 eta-host 相同。
{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  autoPatchelfHook,
  gsettings-desktop-schemas,
  gst_all_1,
  gtk4,
  webkitgtk_6_0,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "eta-desktop";
  version = "0.1.0-rc.12";

  # 同一 release 中 Eta-<ver>-linux-x86_64.tar.gz 与此文件字节完全相同，这里选用不含版本号的固定文件名，URL 仍由 version 拼接。
  src = fetchurl {
    url = "https://github.com/0xfe-project/eta/releases/download/desktop-v${finalAttrs.version}/eta-desktop-linux-x64.tar.gz";
    hash = "sha256-4GqA/UGG/YqBcq81OShEQWQTFkYMMSeHJsVIuqlG0RA=";
  };

  nativeBuildInputs = [
    makeWrapper
    autoPatchelfHook
  ];

  buildInputs = [
    gtk4
    webkitgtk_6_0
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
    # 引入此包仅为了将它的 schema 目录加入 wrapper，二进制本身不链接它，用法见 postFixup。
    gsettings-desktop-schemas
  ];

  # 归档中的两个 ELF 只有 Eta 需要 patch，patch 或 strip 会损坏 nsh/eta-bootstrap。
  # 因此同时关闭两项默认钩子，在 postFixup 中仅对 Eta 执行 autoPatchelf，原因见文件头。
  dontStrip = true;
  dontAutoPatchelf = true;

  installPhase = ''
    runHook preInstall

    app=$out/libexec/eta-desktop
    install -Dm755 Eta $app/Eta
    cp -a nsh $app/nsh

    # nsh 启动时把 URL scheme 的入口写到 $XDG_DATA_HOME/applications/dev.eta.client.desktop，
    # 该入口的 Icon 取自 Eta 同级的 dev.eta.client.png，取不到就不写 Icon 键，启动器只能给通用图标。
    # 归档里这张 png 与 Eta 同级，重打包后必须留在同一目录，只装到 share/icons 不够。
    install -Dm444 dev.eta.client.png $app/dev.eta.client.png

    # 上游桌面入口写的是裸命令 `Exec=Eta %u`，这里改写为 wrapper 的绝对路径，保留行尾 %u、Icon、StartupWMClass 和 MimeType=x-scheme-handler/eta。
    # 修改前先断言这三个字段未变，防止上游变更格式后静默产出无效入口。
    install -Dm444 dev.eta.client.desktop $out/share/applications/dev.eta.client.desktop
    desktopFile=$out/share/applications/dev.eta.client.desktop
    grep -qE '^Exec=Eta( |$)' "$desktopFile"
    grep -qx 'Icon=dev.eta.client' "$desktopFile"
    grep -qx 'StartupWMClass=dev.eta.client' "$desktopFile"
    sed -i -E 's|^Exec=[^ ]*|Exec='"$out"'/bin/eta-desktop|' "$desktopFile"

    # 上游只提供一张 1024x1024 图标。hicolor 的 Directories 表上限为 512x512@2，不识别 1024x1024/apps，因此同时安装到 512x512@2/apps 和 512x512/apps，原因与 pkgs/by-name/axonhub-desktop 相同。
    install -Dm444 dev.eta.client.png $out/share/icons/hicolor/512x512@2/apps/dev.eta.client.png
    install -Dm444 dev.eta.client.png $out/share/icons/hicolor/512x512/apps/dev.eta.client.png

    runHook postInstall
  '';

  postFixup = ''
    # 仅对主程序 Eta 执行 autoPatchelf，绕过 nsh/eta-bootstrap。
    autoPatchelf $out/libexec/eta-desktop/Eta

    # GTK4 文件选择器与主题设置会读取 org.gtk.gtk4.Settings.* 和 org.gnome.desktop.interface，而 NixOS 只把系统 profile 的 schema 放入 XDG_DATA_DIRS，缺失时 GLib 会直接中止进程。
    # 用两条 test -d 断言目录存在，防止上游路径变更后静默失效。
    test -d ${gtk4}/share/gsettings-schemas/${gtk4.name}/glib-2.0/schemas
    test -d ${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}/glib-2.0/schemas

    # 使用 --prefix 而非 --set，保留会话自身的 XDG_DATA_DIRS 以便合并查找。
    makeWrapper $out/libexec/eta-desktop/Eta $out/bin/eta-desktop \
      --prefix XDG_DATA_DIRS : ${gtk4}/share/gsettings-schemas/${gtk4.name}:${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}
  '';

  meta = {
    description = "eta desktop client: the web UI in a native GTK4 window, connected to an eta host";
    longDescription = ''
      The client app for Eta. It renders the same web UI in a native window and
      connects to an Eta host — this computer's or one on the network — instead
      of serving one itself. The host is the package eta-host; the bundled
      nsh launcher (nsh/eta-bootstrap) finds one, or downloads one, and starts it.

      Repackaged from the upstream Linux .tar.gz, which is an app directory plus
      the desktop entry and icon the NSH packager (longbridge/nsh) writes for it.
    '';
    homepage = "https://github.com/0xfe-project/eta";
    downloadPage = "https://github.com/0xfe-project/eta/releases";
    changelog = "https://github.com/0xfe-project/eta/releases/tag/desktop-v${finalAttrs.version}";
    # 上游仓库采用 MIT 许可，归档内嵌的 longbridge/nsh 运行时采用 Apache-2.0 许可。
    license = [lib.licenses.mit lib.licenses.asl20];
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    platforms = ["x86_64-linux"];
    # 上游桌面入口文件名与 StartupWMClass 必须与 modules/ai/eta/desktop.nix 保持一致。
    mainProgram = "eta-desktop";
    desktopName = "dev.eta.client";
  };
})
