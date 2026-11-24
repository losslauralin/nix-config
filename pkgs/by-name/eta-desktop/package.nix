# eta desktop —— 桌面客户端: GTK4 窗口里跑上游的 web UI, 自己不带 host (归档里的 nsh
# 启动器负责找到或下载一个 host, 再把它起起来)。
# 上游: https://github.com/0xfe-project/eta (apps/client, 用 longbridge/nsh 打包)
#
# 上游 desktop-v* 的 Linux 产物只有这一种 (docs/release.md 的「Desktop app」表:
# "App directory and desktop entry"), 所以是重打包, 不是源码构建。
# 归档里的目录结构由 nsh 的 package_linux (crates/nsh-cli/src/package.rs) 按
# apps/client/nsh.json 生成, tar 顶层就一个 `Eta/` (nsh.json 的 name)。下面按
# desktop-v0.1.0-rc.9 那份 tarball 实际的 20 项写 (`tar tzf` 数出来的):
#
#   Eta/Eta                      GTK4 运行时 (nsh 的 release runner), 普通 ELF,
#                                上游已 stripped
#   Eta/nsh/bundle.nshc          编译后的 app
#   Eta/nsh/app.json             窗口标题 / application id (dev.eta.client)
#   Eta/nsh/capabilities.json    权限表; process.execute 里列着 eta-host, 即启动器
#                                会去起一个 host, 而不是自己就是 host
#   Eta/nsh/assets/…             app 的资源, 外加自更新通道 nsh-updater.json
#   Eta/nsh/eta-bootstrap        host 启动器, Bun 单文件可执行: scripts/nsh-client.ts
#                                用 `bun build --compile` 编 nsh-host-bootstrap.ts
#                                生成, 名字与位置由 packages/client-contracts 的
#                                host-launcher.ts 定 (linux -> "eta-bootstrap", 与
#                                bundle.nshc 同级, 运行时按 ./eta-bootstrap 找)
#   Eta/dev.eta.client.desktop   桌面入口 (见下)
#   Eta/dev.eta.client.png       图标, 就是 apps/web/public/Eta-Logo.png 原样 (1024²)
#
# 两个 ELF 要分开处理, 都是 ELF 的性质决定的:
#   * `Eta` 是普通 ELF, NEEDED 里直接写着 GTK4 / WebKitGTK 6.0 / GStreamer 的库
#     (readelf -d 实测), 所以要 patchelf; buildInputs 照上游 docs/linux.md 的
#     Requirements 给, 那张表就是这份清单的依据。
#   * `nsh/eta-bootstrap` 是 Bun 单文件可执行, patchelf 或 strip 改写它就坏 (实测与
#     理由见 pkgs/by-name/eta-host 的文件头)。归档里只有这两个 ELF, 所以这里干脆
#     关掉 strip 与 autoPatchelfHook, 在 postFixup 里只对 `Eta` 显式跑一次
#     autoPatchelf。不靠"把启动器挪走再放回来", 是因为顺序靠不住: autoPatchelfHook
#     的钩子挂在 postFixupHooks 上, 而 stdenv 的 runHook 先跑隐式的 postFixup、再跑
#     postFixupHooks —— 在 postFixup 里放回来的东西会被它接着 patch 一遍。
#     不 patch 的代价是运行时由 programs.nix-ld 供给 ld-linux (本仓库
#     modules/system/nix-ld.nix, 已在本机 host 的 includes 里), 与 eta-host 一样。
#
# 自更新: 发行版带着 nsh 的 updater (docs/release.md 的「The client app's own
# updates」), 它把新版本换到 app 目录里 —— store 只读, 必然停在那一步。升级 =
# 改 version + hash 重 build, 同 host 那份。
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
  version = "0.1.0-rc.10";

  # 固定名那条: 同一个 release 里 Eta-<ver>-linux-x86_64.tar.gz 与它字节相同
  # (size 与 digest 一样), 取名字里不带版本号的这条, URL 仍由 version 拼出来。
  src = fetchurl {
    url = "https://github.com/0xfe-project/eta/releases/download/desktop-v${finalAttrs.version}/eta-desktop-linux-x64.tar.gz";
    hash = "sha256-8YptMTIXH83QRrzl3cP2pDzc/HnXFFJyPZ0rOcQNH6s=";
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
    # 只为它的 schema 目录进 wrapper, 没有东西链接它 —— 见 postFixup。
    gsettings-desktop-schemas
  ];

  # 归档里两个 ELF: 只有 `Eta` 该被 patch, `nsh/eta-bootstrap` 一 patch 就坏。
  # 所以两个开关都关掉, 在 postFixup 里对 `Eta` 单独跑 autoPatchelf (顺序理由见文件头)。
  dontStrip = true;
  dontAutoPatchelf = true;

  installPhase = ''
    runHook preInstall

    app=$out/libexec/eta-desktop
    install -Dm755 Eta $app/Eta
    cp -a nsh $app/nsh

    # 上游的桌面入口: `Exec=Eta %u` (裸可执行名, 要上 PATH)。store 里没有 PATH
    # 这一说, 换成 wrapper 的绝对路径; 行尾的 `%u`、Icon、StartupWMClass
    # (GTK 用 application id 匹配窗口) 与 MimeType=x-scheme-handler/eta 原样留着。
    # 先断言上游还是这个形状: 换成绝对路径或改了 id 时, 构建期就报错,
    # 而不是装出一条点了没反应的条目。
    install -Dm444 dev.eta.client.desktop $out/share/applications/dev.eta.client.desktop
    desktopFile=$out/share/applications/dev.eta.client.desktop
    grep -qE '^Exec=Eta( |$)' "$desktopFile"
    grep -qx 'Icon=dev.eta.client' "$desktopFile"
    grep -qx 'StartupWMClass=dev.eta.client' "$desktopFile"
    sed -i -E 's|^Exec=[^ ]*|Exec='"$out"'/bin/eta-desktop|' "$desktopFile"

    # 图标只有 1024x1024 这一张。hicolor 的 `Directories=` 表到 512x512@2 (= 1024px)
    # 为止, 只放 1024x1024/apps 那档等于不存在; 512x512/apps 是给不认 @2 的查表。
    # 两处都放, 理由同 pkgs/by-name/axonhub-desktop。
    install -Dm444 dev.eta.client.png $out/share/icons/hicolor/512x512@2/apps/dev.eta.client.png
    install -Dm444 dev.eta.client.png $out/share/icons/hicolor/512x512/apps/dev.eta.client.png

    runHook postInstall
  '';

  postFixup = ''
    # 只 patch 那个该 patch 的 ELF (dontAutoPatchelf 关掉了自动那趟)。
    autoPatchelf $out/libexec/eta-desktop/Eta

    # GSettings: GTK4 的对话框 (本 app 的选图/选文件走 nsh 的 picker) 与主题设置读
    # org.gtk.gtk4.Settings.* / org.gnome.desktop.interface, 而 NixOS 只把系统 profile
    # 的 schema 放进 XDG_DATA_DIRS —— 查不到时 GLib 不是回退默认值而是直接终止进程。
    # 两条 test -d 是断言布局, 免得路径变了之后这里静默变成一个 no-op。
    test -d ${gtk4}/share/gsettings-schemas/${gtk4.name}/glib-2.0/schemas
    test -d ${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}/glib-2.0/schemas

    # --prefix 而非 --set: 会话自己的 XDG_DATA_DIRS 得留着, 查找是合并所有目录。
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
    # 上游 MIT; 归档里捆的 NSH 运行时是 longbridge/nsh 的 Apache-2.0 (LICENSE-APACHE)。
    license = [lib.licenses.mit lib.licenses.asl20];
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    platforms = ["x86_64-linux"];
    # 上游桌面入口的文件名与 StartupWMClass, modules/ai/eta/desktop.nix 依赖这三行对得上。
    mainProgram = "eta-desktop";
    desktopName = "dev.eta.client";
  };
})
