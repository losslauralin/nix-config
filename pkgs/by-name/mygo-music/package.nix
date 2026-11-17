# MyGo Music —— 桌面音乐播放器: 本地文件 (MP3/FLAC/Ogg/WAV/m4a) 开箱即用, 其余的
# 曲库、账号、播客、电台来自插件。上游用 MyGo 框架写, 原生 UI, 不起 WebView 当主界面。
#
# 重打包, 不源码构建。上游 (egoist/mygo-music, AGPL-3.0) 源码是公开的, nixpkgs 今天
# 也真有这份 go.mod 要的 1.27.3, 所以这是取舍不是无奈 —— 取舍的理由是源码构建多背两头
# 会静默失效的风险, 却换不到任何东西:
#
# 1. 难点本来不在构建。上游产物与 pulse 那份 MyGo 二进制同形 —— ELF 动态链接, 解释器
#    /lib64/ld-linux-x86-64.so.2, 整个 GTK 栈运行时裸 soname dlopen。所以 patchelf 只补
#    解释器、库走 wrapper 的 LD_LIBRARY_PATH 这一整套, 源码构建一样要做, 一行不少。
# 2. 构建元数据是 `mygo build` 的内部约定。production=1 与 packageName/Version/
#    Identifier/URLSchemes 这些 -X, 加 mygo_nodownload,mygo_noinspector 两个 tag, 都在
#    上游 cmd/mygo/build.go 里拼出来, 不是文档化 API。手抄一份进 ldflags, 上游哪天改一
#    处就是静默漂移 (漏 mygo_nodownload 构建会去抓 native 库, 漏 production=1 inspector
#    留在产物里), 而重打包直接继承他们 CI 出的成品。
# 3. 工具链是会过期的巧合。0.1.24 刚升过 MyGo, 下次跳到一个 nixpkgs 还没有的 Go 版本,
#    源码构建就红, 重打包不看这个。
# 真要打补丁、或上游产物跑不动, 再切源码构建: 换成 buildGo127Module, 其余 (wrapper,
# 图标, installCheck) 原样不动。
#
# 自更新: 走 "包管理器安装" 这个事实给的护栏, 同 pkgs/by-name/pulse 的分析。上游产物里
# packageUpdateFeed 与 packageUpdateKey 已经烧进去了 (他们 CI 就是这么建的), 我们改不动;
# 判据是 mygo/updater.go 的 Enabled(): 它拿 os.MkdirTemp(filepath.Dir(exe)) 探可写性,
# store 对它只读, 探针失败 -> Enabled()=false, 启动后的自动检查根本不发生, 设置里的
# "Check for Updates" 只显示一句不可用。框架里没有提权回退 (二进制搜不到 pkexec/sudo)。
# 残留一条: 以 root 跑时 store 路径可写, 探针会通过 —— 桌面应用不该以 root 跑, 不作为
# 打包问题处理。
#
# 依赖: 二进制 NEEDED 只有 libc 那一组, GTK/WebKitGTK 全是运行时 dlopen, 所以下面这张
# 表必须显式列全 —— 漏一个, 启动时就是 "cannot load libX"。表里每一项都在产物里按
# soname 字符串核过 (不是照抄 pulse):
#   libgtk-3.so.0 / libgdk-3.so.0          -> gtk3
#   libglib / libgobject / libgio-2.0.so.0 -> glib
#   libcairo.so.2                          -> cairo
#   libgdk_pixbuf-2.0.so.0                 -> gdk-pixbuf
#   libpango-1.0.so.0                      -> pango
#   libatk-1.0.so.0                        -> at-spi2-core (nixpkgs 里 atk 已并入)
#   libepoxy.so.0                          -> libepoxy (GL 探测, 没有则退回软件绘制)
#   libX11.so.6                            -> libx11
#   libwayland-client.so.0                 -> wayland
#   libsecret-1.so.0                       -> libsecret (插件登录态)
#   libayatana-appindicator3.so.1          -> libayatana-appindicator (托盘; 缺了只让
#                                            NewTray 报错, 不拦启动, 但上游确实建托盘)
#   libpulse-simple.so.0                   -> libpulseaudio (放音首选)
#   libasound.so.2                         -> alsa-lib (PulseAudio 拿不到时的退路)
#   libwebkit2gtk-4.1.so.0 / libjavascriptcoregtk-4.1.so.0 / libsoup-3.0.so.0
#                                          -> webkitgtk_4_1 + libsoup_3
#
# 关于 webkit: 上游 mygo.config.ts 给 Linux 标的是 webview:false, 于是他们自己的 .deb
# 只依赖 GTK3。但那个开关管的是包元数据, 不是应用能力: 插件登录 (host.webSignIn) 会开
# 一个网页窗口 (internal/app/websignin.go), 加载不到 WebKitGTK 时只报一句"这台电脑无法
# 显示登录页面"。产物里 libwebkit2gtk-4.1.so.0 那条字符串就在, 本机又已经为 Tauri 应用
# 带了 webkitgtk, 闭包几乎不增 —— 所以这里装上, 让插件网页登录可用。
#
# 放音那两个是最容易漏的: 音频输出不是框架的 GTK 半边, 是 mygo 自己的
# audio/output_linux.go —— 先 Dlopen("libpulse-simple.so.0") 走 PulseAudio, 失败再
# Dlopen("libasound.so.2") 走 ALSA, 都拿不到才报错。漏了它们的表现是窗口、界面、这首歌
# 的元数据全都正常, 只有按下播放没有声音, 日志里一句 audio 相关的话都没有 (这两个
# Dlopen 在第一次播放时才发生)。
#
# 还有一条不在 LD_LIBRARY_PATH 上: GIO 的 TLS 后端 (glib-networking 的
# libgiognutls.so) 是 GIO 模块, 靠 GIO_EXTRA_MODULES 找, 不是靠 soname。缺了它,
# WebKitGTK 里任何 https 页面都报 "TLS support is not available" —— 插件的网页登录
# (host.webSignIn) 就死在这里, 而且看起来像"网站挂了", 容易查错方向。
# 同 nixpkgs 里带 WebView 的应用的修法 (例如 qbz): wrapProgram 里 --prefix
# GIO_EXTRA_MODULES。GDK 自己也用 libsoup 发请求, 一起受益。
#
# libdbusmenu-gtk3.so.4 (托盘菜单图标) 在产物里搜不到, 不列。
#
# patchelf 只补解释器、绝不写 rpath: 这族非 PIE ET_EXEC 的 .dynstr 没有余量, 一写 rpath
# 就把 DYNAMIC 搬进只读的首页, ld.so 启动时往 DT_DEBUG 一写就 SIGSEGV。详细实测与两条
# 反证写在 pkgs/by-name/pulse/package.nix 的开头, 不在这里重复。
{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  patchelf,
  nix-update-script,
  addDriverRunpath,
  alsa-lib,
  at-spi2-core,
  cairo,
  gdk-pixbuf,
  glib,
  glib-networking,
  gtk3,
  libayatana-appindicator,
  libepoxy,
  libpulseaudio,
  libsecret,
  libsoup_3,
  libx11,
  pango,
  wayland,
  webkitgtk_4_1,
}: let
  # 过一遍 getLib: makeLibraryPath 拼的是 `$pkg/lib`, 取的是 *默认输出*; glib 与 pango
  # 的 outputs 首项是 bin, 不这么取会得到 glib-bin/lib 这种死路径 (pulse 那份实测过)。
  runtimeLibs = map lib.getLib [
    alsa-lib
    at-spi2-core
    cairo
    gdk-pixbuf
    glib
    gtk3
    libayatana-appindicator
    libepoxy
    libpulseaudio
    libsecret
    libsoup_3
    libx11
    pango
    wayland
    webkitgtk_4_1
  ];
in
  stdenv.mkDerivation (finalAttrs: {
    pname = "mygo-music";
    version = "0.1.25";

    src = fetchurl {
      # asset 名与 tag 都带版本 (上游 mygo build 的固定形状):
      # .../releases/download/v<ver>/mygo-music-<ver>-linux-amd64.tar.gz
      # 正是 nix-update 认得的 GitHub release, 所以 updateScript 能推版本。
      # 只有 linux-amd64/arm64 两份; 本 flake 的 systems 只有 x86_64-linux。
      url = "https://github.com/egoist/mygo-music/releases/download/v${finalAttrs.version}/mygo-music-${finalAttrs.version}-linux-amd64.tar.gz";
      hash = "sha256-tGiBlasxCErTBvA2g23m5XTE/zPlZ/0mTDX3hB1kdCs=";
    };

    nativeBuildInputs = [
      makeWrapper
      patchelf
    ];

    buildInputs = runtimeLibs;

    # 归档把文件平铺在顶层 (mygo-music / mygo-music.desktop / mygo-music.png /
    # icon.png / .mygo-files), 没有单一顶层目录; 不指定的话 stdenv 的 sourceRoot
    # 自动探测会因为顶层数出多个条目而报错。
    sourceRoot = ".";

    installPhase = ''
      runHook preInstall

      install -Dm755 mygo-music $out/bin/mygo-music
      # .mygo-files 是上游 install.sh 用来删旧版本的文件清单, Nix 卸载走 store, 不装。
      # icon.png 与 mygo-music.png 是同一张 1024×1024 的两个名字, 只装一份。
      install -Dm444 mygo-music.desktop $out/share/applications/mygo-music.desktop

      # 图标不能只装 1024x1024/apps: 查找是按 hicolor index.theme 的 `Directories=` 表
      # 逐目录找 <名字>.png, 表里没声明的档名等于不存在 (hicolor 0.18 那张表到
      # 512x512@2/apps 为止, 没有 1024x1024/apps)。只装 1024 那一档, launcher 里名字
      # 对得上、文件找不到 —— Noctalia 的 icon_resolver 就是这样, 图标一片空白。
      # 512x512@2/apps 是表里 Size=512 / Scale=2 的规范位置, 1024 像素的资产正落这儿;
      # 512x512/apps 那份留给只认普通档的消费者 (档名是标称尺寸, 渲染时按请求缩放)。
      install -Dm444 mygo-music.png $out/share/icons/hicolor/512x512@2/apps/mygo-music.png
      install -Dm444 mygo-music.png $out/share/icons/hicolor/512x512/apps/mygo-music.png

      # 上游桌面文件就是裸 `Exec=mygo-music %U` / `Icon=mygo-music`, 正好对上
      # $out/bin/mygo-music 与上面的图标名, 整份照搬 —— 裸命令名随 profile 走, 不落
      # store 路径, GC 安全。断言这几行是为了上游哪天改成绝对路径或去掉 scheme 声明时
      # 在构建期就报错, 而不是静默装出一份点了没反应、或插件链接点不开的条目。
      desktopFile=$out/share/applications/mygo-music.desktop
      grep -qx 'Exec=mygo-music %U' "$desktopFile"
      grep -qx 'Icon=mygo-music' "$desktopFile"
      grep -qx 'MimeType=x-scheme-handler/mygo-music;' "$desktopFile"

      runHook postInstall
    '';

    # GTK3 的对话框要读 org.gtk.Settings.*, schema 在 gtk3 包里, 而 NixOS 只把系统
    # profile 的 schema 放进 XDG_DATA_DIRS —— store 包不自带就一个也查不到。查不到时
    # GLib 不是回退默认值, 而是 g_error 直接终止进程: 打开一个 GTK 对话框 (设置里选
    # 目录 / 文件) 应用当场 SIGABRT。(同 pkgs/by-name/pulse 记的那一条。)
    # --prefix 而非 --set: 会话自己的 XDG_DATA_DIRS 与 LD_LIBRARY_PATH 得留着。
    postFixup = ''
      # schema 目录按 <pkg>/share/gsettings-schemas/<name> 摆 (glib setup hook 的
      # 布局)。在这里断言而不是相信这个路径: 布局一变包装就指向空目录, 这条修复会
      # 静默失效。
      test -d ${gtk3}/share/gsettings-schemas/${gtk3.name}/glib-2.0/schemas

      # 放音那两个 soname 是唯一"界面全对、就是没声音"的依赖, 断言它们真在
      # LD_LIBRARY_PATH 指的目录里, 而不是相信 attr 名与输出的对应关系。
      test -e ${lib.getLib libpulseaudio}/lib/libpulse-simple.so.0
      test -e ${lib.getLib alsa-lib}/lib/libasound.so.2

      # GIO 的 TLS 后端。断言 giognutls 还在那个目录里: 名字或布局一变, 这一项就
      # 静默失效, 表现又是"网页登录报 TLS support is not available"。
      ls ${glib-networking}/lib/gio/modules | grep -q gnutls

      wrapProgram $out/bin/mygo-music \
        --prefix XDG_DATA_DIRS : ${gtk3}/share/gsettings-schemas/${gtk3.name} \
        --prefix GIO_EXTRA_MODULES : ${glib-networking}/lib/gio/modules \
        --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs} \
        --prefix LD_LIBRARY_PATH : ${addDriverRunpath.driverLink}/lib

      # 只补解释器 (理由见文件头)。必须排在 wrapProgram 之后: 它把真二进制挪到
      # .mygo-music-wrapped, 这时 $out/bin/mygo-music 已经是脚本, patchelf 碰不了。
      patchelf --set-interpreter ${stdenv.cc.bintools.dynamicLinker} $out/bin/.mygo-music-wrapped
    '';

    # 第二条 --prefix 是给 GL 的: 原生 UI 用 GtkGLArea 画 (探不到 GL 就退回
    # GtkDrawingArea), 而厂商 GL/EGL 驱动只在硬件驱动库目录里 —— 那不是任何包的
    # store 路径, 是 hardware.graphics 决定的 /run/opengl-driver (driverLink), 拼不进
    # makeLibraryPath 那份列表, 只能单独给一条。没有 GPU 驱动的机器上这个目录不存在,
    # LD_LIBRARY_PATH 里多一个死路径不影响查找, 所以无条件加。

    # 这个包的数字全对也可能起不来: patchelf 写坏的二进制构建期一路绿, 只有运行时在
    # ld.so 里 SIGSEGV。无显示时应用自己打印 "mygo: cannot open display" 后退出, 被
    # loader 杀掉则是 128+11, 挂住则是 124。所以只断言 "它自己退出了", 不锚定上游文案。
    doInstallCheck = true;
    installCheckPhase = ''
      # 解释器路径是手写进去的, 先确认它真落在磁盘上: 没有动态链接器的平台上
      # dynamicLinker 是个不存在的占位路径, 那次 patchelf 就成了空转, 而构建照样成功。
      test -x "$(patchelf --print-interpreter $out/bin/.mygo-music-wrapped)"

      rc=0
      out=$(timeout 60 $out/bin/mygo-music 2>&1) || rc=$?
      echo "installCheck: mygo-music rc=$rc" >&2
      # 写成 || 而不是 &&: phase 跑在 set -e 下, 应用哪天不说话时
      # `[ -n "$out" ] && echo` 会返回 1, 把构建误判成失败。
      [ -n "$out" ] || out="(无输出)"
      echo "$out" >&2
      if [ "$rc" -ge 124 ]; then
        echo "installCheck: mygo-music 没能自己退出 (rc=$rc) —— ELF/loader 那一层坏了" >&2
        exit 1
      fi
    '';

    passthru.updateScript = nix-update-script {};

    meta = {
      description = "Desktop music player for your files, with plugins for the rest";
      longDescription = ''
        MyGo Music 播放本地音乐文件 (MP3、FLAC、Ogg Vorbis、WAV, 以及 .m4a 里的 ALAC/
        FLAC/AAC 与 .aac), 带标签、封面与 .lrc 歌词, 另有播放列表、喜欢的歌、搜索、
        专辑、艺人、队列与正在播放页; 曲库、账号、播客、电台、评论等能力由插件提供。
        本包重打包上游 Linux 产物并补上 NixOS 缺的运行时环境, 自更新由包管理器接管 ——
        理由见文件开头。
      '';
      homepage = "https://github.com/egoist/mygo-music";
      downloadPage = "https://github.com/egoist/mygo-music/releases";
      changelog = "https://github.com/egoist/mygo-music/blob/v${finalAttrs.version}/CHANGELOG.md";
      license = lib.licenses.agpl3Only;
      # 源码公开 (AGPL-3.0), 但本包选的是上游 CI 出的二进制, 不是从源码构建的 ——
      # 标注照实写, 不冒充源码构建 (与 pulse 那种"源码私有"不是一回事)。
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      maintainers = [];
      platforms = ["x86_64-linux"];
      mainProgram = "mygo-music";
    };
  })
