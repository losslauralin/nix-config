# eta desktop —— 桌面客户端: GTK4 窗口里跑上游的 web UI, 连的是一个 host (自己不跑 host)。
# 上游: https://github.com/0xfe-project/eta (apps/client, 用 longbridge/nsh 打包)
#
# 上游 desktop-v* 的 Linux 产物只有这一种 (docs/release.md 的「Desktop app」表:
# "App directory and desktop entry"), 所以是重打包, 不是源码构建。
# 归档里的目录结构由 nsh 的 package_linux (crates/nsh-cli/src/package.rs) 按
# apps/client/nsh.json 生成, tar 顶层就一个 `Eta/` (nsh.json 的 name):
#
#   Eta/Eta                      GTK4 运行时 (TSX 应用的 release runner), 普通 ELF
#   Eta/nsh/bundle.nshc          编译后的 app
#   Eta/nsh/app.json             窗口标题 / application id (dev.eta.client)
#   Eta/nsh/assets/…             app 的资源
#   Eta/nsh/eta-host             host 启动器, Bun 单文件可执行 (scripts/nsh-client.ts
#                                用 `bun build --compile` 生成后放进 nsh/)
#   Eta/dev.eta.client.desktop   桌面入口 (见下)
#   Eta/dev.eta.client.png       图标, 就是 apps/web/public/Eta-Logo.png 原样 (1024²)
#
# 两处与 host 那份包 (pkgs/by-name/eta-host) 不同, 都是 ELF 的性质决定的:
#   * `Eta` 是普通 ELF, 直接 NEEDED GTK4 与 WebKitGTK 6.0 —— 上游 docs/linux.md 的
#     Requirements 明写运行处要有 GTK 4.14+、WebKitGTK 6.0、GStreamer, 所以走
#     autoPatchelfHook + 显式 buildInputs; buildInputs 那份清单照的就是那张表。
#   * `nsh/eta-host` 是 Bun 单文件可执行, 被 patchelf 改写就段错误 (实测与理由见
#     pkgs/by-name/eta-host 的文件头)。autoPatchelfHook 和 fixup 的 strip 都不分
#     文件, 所以它整个 fixup 阶段不躺在 $out 里, 由 postFixup 从 $src 原样解出来 ——
#     运行时靠 host 的 programs.nix-ld 供给 ld-linux。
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
  version = "0.1.0-rc.9";

  # 固定名那条: 同一个 release 里 Eta-<ver>-linux-x86_64.tar.gz 与它字节相同
  # (size 与 digest 一样), 取名字里不带版本号的这条, URL 仍由 version 拼出来。
  src = fetchurl {
    url = "https://github.com/0xfe-project/eta/releases/download/desktop-v${finalAttrs.version}/eta-desktop-linux-x64.tar.gz";
    hash = "sha256-fpgVaabXbc5CMwIiFewKtuboXWwmbb6/+aDbVQsPnWA=";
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

  installPhase = ''
    runHook preInstall

    app=$out/libexec/eta-desktop
    install -Dm755 Eta $app/Eta
    cp -a nsh $app/nsh

    # 启动器整个 fixup 阶段不能出现在 $out 里, 由 postFixup 放到这里。
    rm "$app/nsh/eta-host"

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
    # Bun 单文件可执行: 原样解出来, 不 patch (理由见文件头)。
    tar -xOf $src Eta/nsh/eta-host > $out/libexec/eta-desktop/nsh/eta-host
    chmod 555 $out/libexec/eta-desktop/nsh/eta-host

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
      of serving one itself; the host is the package eta-host.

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
