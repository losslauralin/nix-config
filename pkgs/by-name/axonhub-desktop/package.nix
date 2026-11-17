# AxonHub Desktop —— AI 网关的本地 GUI 应用 (MyGo 框架, GTK3 + WebKitGTK 前端)。
# 上游: https://github.com/looplj/axonhub (cmd/axonhub-desktop)
#
# 它内嵌的就是同一个 server (main.go 直接 import internal/server, 起 fx 之后
# 由面板走 loopback 连自己), 所以这个 app 开着 = 网关开着, 关掉即断。网关只
# 綁 loopback (listenHostAllowed 只放行回环, 除非用户在设置页明确开 LAN)。
#
# 取 .tar.gz 而不是 .deb: 前者是 "安装后的应用" 形态 (axonhub-desktop +
# .desktop + 1024px 图标), 一个 fetchurl, 不需要 dpkg; .deb 那份的桌面文件是
# 绝对路径 `/opt/...`, 还得改写。tar 里另有 tray.png / tray-template.png /
# .mygo-files: 前两个是前端资源 (应用内嵌, 托盘图也从 bundle 读), 最后一个是
# MyGo 更新器的文件清单, 都不装 —— 理由与 pulse 那份一致。
#
# 自更新: MyGo 的 updater 判断 "能不能自更新" 靠的是 "能不能在可执行文件所在目录
# 建临时文件", 且整个框架没有提权回退。store 路径对用户只读, 探针必然失败,
# Enabled() 返回 false —— 自动检查根本不启动。护栏由 "由包管理器安装" 这个事实
# 给出, 不需要补丁; 升级 = 改 version + hash 重 build。
#
# 依赖: 二进制 NEEDED 只有 libdl/libpthread/libc, 整个 GTK3/WebKitGTK 栈是运行时
# 用裸 soname dlopen 的 (mygo 的 purego.Dlopen), 所以下面那 15 个包必须列全 ——
# 漏一个就是启动时 "cannot load libX"。相对 pulse 多出的四个是本 app 自己的:
# libsecret (凭据)、libgtk-layer-shell、libwayland-client, 以及 glib-networking
# (不是 dlopen 目标, 是 GIO 的 TLS 后端, 见 postFixup)。
#
# 不能写 RPATH, 只能走 LD_LIBRARY_PATH: 上游 Go 工具链出的是非 PIE 的 ET_EXEC
# (FLAGS_1 里没有 PIE), 段布局没有余量, patchelf 写 rpath 会把 DYNAMIC 搬到首页
# 空白处而那一页属于只读的 PT_LOAD, ld.so 启动时往 DT_DEBUG 写调试器 rendezvous
# 就 SIGSEGV, 连 main 都到不了。pulse 那份包把实测过程写得比这里更细。
# 只改解释器是安全的 (patchelf 把 INTERP 塞进已有的空隙, 不动动态段)。
{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  patchelf,
  nix-update-script,
  at-spi2-core,
  cairo,
  fontconfig,
  gdk-pixbuf,
  glib,
  glib-networking,
  gsettings-desktop-schemas,
  gtk3,
  gtk-layer-shell,
  libayatana-appindicator,
  libepoxy,
  libsecret,
  libsoup_3,
  libx11,
  pango,
  wayland,
  webkitgtk_4_1,
}: let
  # 裸 soname dlopen 的库, 见文件头。过一遍 getLib 是必要的: glib / pango 的
  # 默认输出是 *-bin, 那里不装 .so, 直接拼 $pkg/lib 会得到死路径。
  runtimeLibs = map lib.getLib [
    at-spi2-core
    cairo
    fontconfig
    gdk-pixbuf
    glib
    gtk3
    gtk-layer-shell
    libayatana-appindicator
    libepoxy
    libsecret
    libsoup_3
    libx11
    pango
    wayland
    webkitgtk_4_1
  ];
in
  stdenv.mkDerivation (finalAttrs: {
    pname = "axonhub-desktop";
    version = "1.0.0-rc.4";

    src = fetchurl {
      # asset 名带版本, tag 是 v<ver>, 与 pulse 同形 —— 默认的 nix-update-script
      # 就认得。注意 tag 是预发布: 推版本时若它只挑稳定版, 加 `--version=unstable`。
      url = "https://github.com/looplj/axonhub/releases/download/v${finalAttrs.version}/axonhub-desktop-${finalAttrs.version}-linux-amd64.tar.gz";
      hash = "sha256-lHvOFbp+RN6WsSnIc4HR5+nrCCoO1j1Y1+6XVV7Lc2w=";
    };

    nativeBuildInputs = [
      makeWrapper
      patchelf
    ];

    buildInputs = runtimeLibs;

    # 归档把文件平铺在顶层 (二进制 / .desktop / png / .mygo-files), 没有单一顶层
    # 目录; 不指定的话 stdenv 的自动探测会因为顶层多个条目而报
    # "unpacker produced multiple directories"。
    sourceRoot = ".";

    installPhase = ''
      runHook preInstall

      install -Dm755 axonhub-desktop $out/bin/axonhub-desktop

      # 上游桌面文件就是 `Exec=axonhub-desktop` / `Icon=axonhub-desktop`, 正好对上
      # $out/bin 与本包的图标名, 整份照搬; 断言那两行是为了上游哪天换成绝对路径时
      # 构建期就报错, 而不是装出一条点了没反应的条目。
      install -Dm444 axonhub-desktop.desktop $out/share/applications/axonhub-desktop.desktop
      desktopFile=$out/share/applications/axonhub-desktop.desktop
      grep -qx 'Exec=axonhub-desktop' "$desktopFile"
      grep -qx 'Icon=axonhub-desktop' "$desktopFile"

      # 只有一张 1024x1024。不能只装 1024x1024/apps: 主题查找按 hicolor 的
      # `Directories=` 表逐档找, 表里到 512x512@2 为止, 只放 1024 那档等于不存在。
      # 两处都放, 理由同 pulse 那份包。
      install -Dm444 axonhub-desktop.png $out/share/icons/hicolor/512x512@2/apps/axonhub-desktop.png
      install -Dm444 axonhub-desktop.png $out/share/icons/hicolor/512x512/apps/axonhub-desktop.png

      runHook postInstall
    '';

    # GSettings: GTK3 的对话框与主题设置读 org.gtk.Settings.* / org.gnome.desktop.interface,
    # schema 分别落在 gtk3 与 gsettings-desktop-schemas 里, 而 NixOS 只把系统 profile 的
    # schema 放进 XDG_DATA_DIRS —— 查不到时 GLib 不是回退默认值而是直接终止进程。
    #
    # GIO_EXTRA_MODULES: NixOS 默认没有 glib-networking, GIO 的 TLS 后端退化成
    # GDummyTlsBackend, WebKit 里任何 https 都发不出去 (静默不渲染远程图/图标)。
    #
    # 两条都用 --prefix: 会话自己的 XDG_DATA_DIRS / GIO_EXTRA_MODULES 必须留着,
    # 查找是合并所有目录, 顺序不决定谁胜出。
    postFixup = ''
      test -d ${gtk3}/share/gsettings-schemas/${gtk3.name}/glib-2.0/schemas
      test -d ${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}/glib-2.0/schemas

      wrapProgram $out/bin/axonhub-desktop \
        --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs} \
        --prefix XDG_DATA_DIRS : ${gtk3}/share/gsettings-schemas/${gtk3.name}:${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name} \
        --suffix GIO_EXTRA_MODULES : ${glib-networking}/lib/gio/modules

      # 必须在 wrapProgram 之后: 它把真二进制挪到 .axonhub-desktop-wrapped,
      # 此时 $out/bin/axonhub-desktop 已经是个 shell 脚本, patchelf 碰不了。
      # 只补解释器, 不写 rpath —— 理由见文件头。
      patchelf --set-interpreter ${stdenv.cc.bintools.dynamicLinker} $out/bin/.axonhub-desktop-wrapped
    '';

    # 上面的解释器是手写进去的, 先断言它落在磁盘上; 再断言应用自己能退出。
    # 无显示时它应当自己失败退出, 被 loader 杀掉是 128+11, 挂住是 124 —— 后两种
    # 都说明 ELF/loader 这一层坏了, 而那正是本包唯一动过的地方。
    doInstallCheck = true;
    installCheckPhase = ''
      test -x "$(patchelf --print-interpreter $out/bin/.axonhub-desktop-wrapped)"

      rc=0
      out=$(timeout 60 $out/bin/axonhub-desktop 2>&1) || rc=$?
      echo "installCheck: axonhub-desktop rc=$rc" >&2
      [ -n "$out" ] || out="(无输出)"
      echo "$out" >&2
      if [ "$rc" -ge 124 ]; then
        echo "installCheck: 没能自己退出 (rc=$rc) —— ELF/loader 那一层坏了" >&2
        exit 1
      fi
    '';

    passthru.updateScript = nix-update-script {};

    meta = {
      description = "Desktop app for the AxonHub AI gateway: one local endpoint for OpenAI, Anthropic and Gemini APIs";
      longDescription = ''
        GUI for AxonHub: the gateway server runs embedded in the app and listens
        on loopback only, and the panel talks to it over that loopback address.
        The app being open is what keeps the gateway reachable; quitting it
        closes the endpoint. Settings (port, LAN sharing, database) live in the
        app's own config.yml.

        Repackaged from the upstream Linux .tar.gz: the app is a Go binary with a
        MyGo (GTK3 + WebKitGTK) frontend, linking nothing but libc and loading
        the rest at runtime by soname.
      '';
      homepage = "https://github.com/looplj/axonhub";
      downloadPage = "https://github.com/looplj/axonhub/releases";
      changelog = "https://github.com/looplj/axonhub/releases/tag/v${finalAttrs.version}";
      # 上游整体 Apache-2.0, 类型转换目录 llm/ 是 LGPL-3.0 (上游 NOTICE 第 2 条);
      # 二进制里两半都在。
      license = [lib.licenses.asl20 lib.licenses.lgpl3];
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      maintainers = [];
      platforms = ["x86_64-linux"];
      mainProgram = "axonhub-desktop";
    };
  })
