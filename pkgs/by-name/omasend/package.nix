# Omasend 是 LocalSend 协议的客户端，用 Rust 编写，界面由 NSH (longbridge/nsh) 在 GTK4 上渲染。
# 上游代码位于 https://github.com/huacnlee/omasend，采用 MIT 许可，内置简体中文本地化。
# 这里直接重打包上游 Linux .tar.gz，不从源码构建：上游产物是 cargo 编译出的 stripped PIE，
# 依赖集合稳定（见下方 buildInputs 的依据），源码构建反而要维护 Rust 版本和 NSH 运行时。
#
# 归档实测为平铺结构，没有单一顶层目录，因此 sourceRoot = "."：
#
#   omasend                     ELF pie (stripped)
#   packaging/omasend.desktop   Exec=omasend  Icon=omasend  StartupWMClass=omasend
#                               Comment/Comment[zh_CN] 已带中文
#   assets/omasend.png          1024x1024 图标
#   LICENSE  README.md
#
# desktop 在 packaging/、图标在 assets/ 下，与 mygo-music 等把 desktop 和图标放在根目录的产物不同，
# installPhase 的路径必须按上面的结构书写，否则会构建失败而不是装出一份缺图标的入口。
#
# 镜像内没有 nsh/ 资源目录，NSH 应用包已经编译进二进制，安装步骤因此比 eta-desktop 和 piliplus 简单。
#
# 上游带自更新菜单项，它尝试把新版本写回应用目录，而 Nix store 只读，该菜单项在 Nix 管理下必然失败。
# 升级版本时运行 `just up omasend` 更新同目录 source.json 再重新构建。
#
# 与 localsend 桌面客户端的关系：两者都说 LocalSend 协议（默认端口 53317），互相可见、可收发。
# 本包只提供 app 表面，防火墙端口由模块切面负责，不在包里做任何网络配置。
{
  lib,
  stdenv,
  callPackage,
  autoPatchelfHook,
  makeWrapper,
  cairo,
  fontconfig,
  glib,
  graphene,
  gtk4,
  harfbuzz,
  pango,
}: let
  rel = callPackage ../../lib/fetchGitHubRelease.nix {} ./source.json;

  # 上游 desktop 入口的字段。构建期逐行断言，防止上游改格式后静默装出一份找不到图标或
  # 窗口无法与 desktop 条目关联的入口。
  desktopAssertions = [
    "Exec=omasend"
    "Icon=omasend"
    "StartupWMClass=omasend"
  ];
in
  stdenv.mkDerivation {
    pname = "omasend";
    inherit (rel) version src;

    nativeBuildInputs = [
      autoPatchelfHook
      makeWrapper
    ];

    # 列表来自对上游 0.5.0 二进制的 ldd 实测 NEEDED 段：
    # libharfbuzz.so.0 libfontconfig.so.1 libpangoft2-1.0.so.0 libpangocairo-1.0.so.0
    # libpango-1.0.so.0 libgobject-2.0.so.0 libglib-2.0.so.0 libcairo.so.2 libgtk-4.so.1
    # libgraphene-1.0.so.0 libgio-2.0.so.0
    # 既没有 WebKitGTK 也没有 GStreamer，NSH 的 GTK4 渲染路径不经过这两者，
    # 因此不需要 modules/desktop/platform 里的 gstreamer 切面，也不需要 webkitgtk_* 依赖。
    # autoPatchelfHook 在缺任意一项时会让构建失败，列表必须与 ldd 保持一致。
    buildInputs = [
      cairo
      fontconfig
      glib
      graphene
      gtk4
      harfbuzz
      pango
    ];

    # 归档把文件平铺在根目录，没有单一顶层目录。
    sourceRoot = ".";

    installPhase = ''
      runHook preInstall

      install -Dm755 omasend $out/bin/omasend
      install -Dm444 packaging/omasend.desktop $out/share/applications/omasend.desktop

      desktopFile=$out/share/applications/omasend.desktop
      ${lib.concatMapStringsSep "\n" (line: ''grep -qx ${lib.escapeShellArg line} "$desktopFile"'') desktopAssertions}

      # 上游只提供一张 1024x1024 图标（file assets/omasend.png 实测 1024 x 1024）。
      # hicolor 的 index.theme 最高只声明 512x512@2/apps，该目录对应 1024px；
      # 写入 hicolor/1024x1024/apps 不会被图标主题索引，repo-guard 也会拦。
      # 因此同时安装到 512x512@2/apps（高分屏取到原尺寸）和 512x512/apps（普通屏由主题缩放）。
      install -Dm444 assets/omasend.png $out/share/icons/hicolor/512x512@2/apps/omasend.png
      install -Dm444 assets/omasend.png $out/share/icons/hicolor/512x512/apps/omasend.png

      runHook postInstall
    '';

    postFixup = ''
      # GTK4 的设置对话框和主题读取 org.gtk.gtk4.Settings.* 与 org.gnome.desktop.interface，
      # NixOS 只把系统 profile 的 schema 放进 XDG_DATA_DIRS，缺失时 GLib 会直接中止进程。
      # 先用 test -d 断言路径存在，防止 gtk4 升级后目录布局变化被静默忽略。
      test -d ${gtk4}/share/gsettings-schemas/${gtk4.name}/glib-2.0/schemas

      # 用 --prefix 而非 --set 合并而非覆盖会话自身的 XDG_DATA_DIRS。
      #
      # 这里不设置 GSK_RENDERER、GDK_SCALE 或 GDK_DPI_SCALE：
      # 缩放与渲染由合成器和主机的 GPU 配置决定，写死在包里会让同一份二进制在不同屏幕配置下互相打架。
      wrapProgram $out/bin/omasend \
        --prefix XDG_DATA_DIRS : ${gtk4}/share/gsettings-schemas/${gtk4.name}
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      # desktop 入口的三行在 installPhase 已断言过，这里再从安装结果侧确认文件确实落地。
      test -f $out/share/applications/omasend.desktop
      grep -qx 'Exec=omasend' $out/share/applications/omasend.desktop
      grep -qx 'Icon=omasend' $out/share/applications/omasend.desktop
      grep -qx 'StartupWMClass=omasend' $out/share/applications/omasend.desktop

      # Icon=omasend 必须在 hicolor 里找到同名图标，否则托盘和窗口列表只能拿到通用图标。
      test -f $out/share/icons/hicolor/512x512@2/apps/omasend.png
      test -f $out/share/icons/hicolor/512x512/apps/omasend.png

      test -x $out/bin/omasend

      # 无 display 时 GTK4 启动会失败并自行退出；若退出码达到 124 说明进程挂死，
      # 意味着动态库或 wrapper 那一层坏了，而不是"没有显示器"这一预期失败。
      rc=0
      out=$(timeout 60 $out/bin/omasend 2>&1) || rc=$?
      echo "installCheck: omasend rc=$rc" >&2
      [ -n "$out" ] || out="(无输出)"
      echo "$out" >&2
      if [ "$rc" -ge 124 ]; then
        echo "installCheck: omasend 没能自己退出 (rc=$rc) —— ELF/loader 那一层坏了" >&2
        exit 1
      fi
    '';

    meta = {
      description = "LocalSend-compatible file and text transfer client built with Rust and NSH (GTK4)";
      longDescription = ''
        Omasend 是 LocalSend 协议的官方互操作客户端，与 LocalSend 桌面端和手机端在同一局域网内
        双向可见，可以互发文件和文字。它提供原生 GTK4 界面，内置简体中文本地化。

        本包重打包上游发布的 Linux .tar.gz。
      '';
      homepage = "https://github.com/huacnlee/omasend";
      inherit (rel) downloadPage changelog;
      license = lib.licenses.mit;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      maintainers = [];
      platforms = ["x86_64-linux"];
      mainProgram = "omasend";
    };
  }
