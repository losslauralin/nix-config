# Disktree 是按容量环形色块显示磁盘占用的 GTK4 桌面应用，用 longbridge/nsh 框架打包。
# 上游 https://github.com/huacnlee/disktree 的 Rust 扫描器编译进主程序，UI 由 nsh 运行时绘制，
# 因此这里直接重打包上游 CI 产物，不重新编译 Rust 源码。
#
# 归档是平铺的，没有单一顶层目录，因此 sourceRoot = ".":
#   disktree               shell 启动器: exec 同目录的 disktree-host, --version 时读 .disktree-install
#   disktree-host          GTK4 主程序，即 nsh 的 Linux release runner 与本应用 Rust 根的组合
#   .disktree-install      版本与目标三元组 (v0.2.0 x86_64-unknown-linux-gnu)，启动器 --version 时读取
#   disktree.desktop       Exec=disktree  Icon=disktree，没有 StartupWMClass；安装时改名为 <应用 id>.desktop，原因见 installPhase
#   resources/icon.svg     唯一图标，1024x1024 svg
#   nsh/app.json           {"id": "com.huacnlee.disktree", "version": "0.1.8"}
#   nsh/assets/nsh-updater.json  自更新通道配置
#   LICENSE  LICENSE.nsh  .disktree-install
#
# 主程序 disktree-host 按 nsh 的约定在可执行文件同级找 `nsh/` 目录，依据是 crates/nsh-linux-app/src/lib.rs 的 setup():
# 它用 current_exe().canonicalize().parent().join("nsh") 定位 app.json 和 assets。
# 因此 disktree-host 装在 $out/libexec/disktree/，与该目录下的 nsh/ 和 resources/ 相邻。
# 不能用 wrapProgram 直接包 libexec 下的主程序: 它会把真二进制改名成 .disktree-wrapped，
# 同级就找不到 nsh/ 了。所以 makeWrapper 的输入是 libexec 下的启动器，输出是 bin 下的脚本。
#
# 不采用 pkgs/lib/mkMyGoApp.nix: 那个构造器针对 GTK3 + WebKitGTK + purego 的 MyGo 应用，
# 包含 libayatana-appindicator、GSettings schema、gnutls GIO 模块和 1024px png 图标等前提。
# 本应用没有 WebKit，图标只有 svg，依赖全是 ELF NEEDED，用 autoPatchelfHook 处理 RPATH 即可。
#
# 依赖清单来自 readelf -d 实测的 NEEDED 段，不是猜的:
#   libharfbuzz.so.0 libfontconfig.so.1 libpangoft2-1.0 libpangocairo-1.0 libpango-1.0
#   libgobject-2.0 libglib-2.0 libcairo.so.2 libgstaudio-1.0 libgstbase-1.0 libgstreamer-1.0
#   libgstapp-1.0 libgtk-4.so.1 libgraphene-1.0 libgio-2.0
# libgstaudio 和 libgstbase 来自 gst-plugins-base，libgstapp 也来自 gst-plugins-base，
# libgstreamer 来自 gstreamer。少了任何一个 autoPatchelfHook 都会在 fixup 阶段失败。
# 宿主侧还需要 desktop._.platform._.gstreamer 提供实际的 GStreamer 插件（appsink、autoaudiosink），
# 那是会话级运行时依赖，与这里补齐 soname 是两件不同的事。
#
# 图标只有 resources/icon.svg，desktop 文件写的是 Icon=disktree，因此装到
# hicolor/scalable/apps/disktree.svg。上游没有 1024 png，不能装到 hicolor/1024x1024/apps:
# hicolor 的 index.theme 也没声明该目录。
#
# 自更新在 Nix 下不可用: nsh 的安装器用 can_install() 探测“可执行文件所在目录能否建临时目录”，
# Nix store 只读，因此它只会走 “Download the update from GitHub Releases” 分支，不会改动 $out。
# 不删 nsh/assets/nsh-updater.json，因为 nsh_updater 会读它判断安装来源，缺文件属于异常路径。
# 升级走 `just up disktree` 更新同目录 source.json 后重新构建。
#
# 缩放和渲染后端交给合成器: 这里不设置 GDK_SCALE、GDK_DPI_SCALE 或 GDK_BACKEND，
# 也不加 WebKit 相关变量。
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
  gst_all_1,
}: let
  rel = callPackage ../../lib/fetchGitHubRelease.nix {} ./source.json;

  # GTK4 的对话框和主题设置读 org.gtk.gtk4.Settings.* 与 org.gnome.desktop.interface。
  # nixpkgs 的 glib 只在构建期通过 setup-hook 暴露 schema 目录，运行时需要会话自己把
  # gtk4 的 share/gsettings-schemas 加进 XDG_DATA_DIRS，否则 GLib 报 schema 缺失。
  gtkSchemas = "${gtk4}/share/gsettings-schemas/${gtk4.name}";
in
  stdenv.mkDerivation (finalAttrs: {
    pname = "disktree";
    inherit (rel) version src;

    # 归档平铺在根目录，tar 解包后没有单一顶层目录。
    sourceRoot = ".";

    nativeBuildInputs = [
      autoPatchelfHook
      makeWrapper
    ];

    buildInputs = [
      cairo
      fontconfig
      glib
      graphene
      gtk4
      harfbuzz
      pango
      gst_all_1.gstreamer
      gst_all_1.gst-plugins-base
    ];

    installPhase = ''
      runHook preInstall

      app=$out/libexec/${finalAttrs.pname}

      # 上游产物是启动器 + 真二进制 + 版本文件三件套，缺一个启动就会失败:
      # disktree 解析自身路径后 exec 同目录的 disktree-host，--version 则读 .disktree-install。
      install -Dm755 ${finalAttrs.pname} $app/${finalAttrs.pname}
      install -Dm755 ${finalAttrs.pname}-host $app/${finalAttrs.pname}-host
      install -Dm444 .disktree-install $app/.disktree-install

      # nsh 在可执行文件同级查找 app.json（应用 id、窗口标题）、assets（含 nsh-updater.json）
      # 和 resources/icon.svg，因此整目录平铺复制，不拆散。
      cp -a nsh $app/nsh
      cp -a resources $app/resources

      install -Dm444 ${finalAttrs.pname}.desktop $out/share/applications/com.huacnlee.disktree.desktop

      # 桌面入口文件名必须等于应用的 id。nsh 的 Linux release runner 用
      # gtk::Application::builder().application_id() 建应用（见 crates/nsh-linux-app/src/lib.rs 与
      # crates/nsh-platform-linux/src/app.rs），GTK4 的 Wayland 后端把 application id 当作窗口的
      # app_id，于是合成器按 <app_id>.desktop 查不到 disktree.desktop 里的图标和任务栏归组。
      # 上游用自己的 scripts/build-release.py 打包，产物沿用 Exec 名，与 nsh 官方 packager
      # 写 <id>.desktop 的约定不一致，因此这里改名安装，文件内容保持上游原样。
      desktopFile=$out/share/applications/com.huacnlee.disktree.desktop
      grep -qx 'Exec=${finalAttrs.pname}' "$desktopFile"
      grep -qx 'Icon=${finalAttrs.pname}' "$desktopFile"

      # 唯一图标是 1024x1024 的 svg，按 scalable 安装，不伪造 1024 png。
      install -Dm444 resources/icon.svg $out/share/icons/hicolor/scalable/apps/${finalAttrs.pname}.svg

      # 上游同时以 MIT（应用本体）和 Apache-2.0（内嵌的 nsh 运行时，见 LICENSE.nsh）发布，
      # 两个许可文件都要随二进制分发。
      install -Dm444 LICENSE $out/share/licenses/${finalAttrs.pname}/LICENSE
      install -Dm444 LICENSE.nsh $out/share/licenses/${finalAttrs.pname}/LICENSE.nsh

      # $out/bin 里放 makeWrapper 脚本而不是软链接，壳里 exec 的是 libexec 下的启动器（再由它 exec host），
      # 于是 current_exe 的父目录仍然有 nsh/，同时能把 schema 目录加进 XDG_DATA_DIRS。
      # 用 --prefix 而非 --set，保留会话自身的 XDG_DATA_DIRS 以便合并查找。
      # 先断言 schema 目录确实存在，否则上游改名后 wrapper 会指向空目录而静默失效。
      test -d ${gtkSchemas}/glib-2.0/schemas
      makeWrapper $app/${finalAttrs.pname} $out/bin/${finalAttrs.pname} \
        --prefix XDG_DATA_DIRS : ${gtkSchemas}

      runHook postInstall
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      # nsh 运行时的资源定位依赖这几个文件与主程序同目录，缺任何一个都会在启动阶段报
      # “Cannot locate the installed app” 或读不到应用 id。
      app=$out/libexec/${finalAttrs.pname}
      test -x $app/${finalAttrs.pname}
      test -x $app/${finalAttrs.pname}-host
      test -f $app/.disktree-install
      test -f $app/nsh/app.json
      test -f $app/nsh/assets/nsh-updater.json
      test -f $app/resources/icon.svg
      test -f $out/share/icons/hicolor/scalable/apps/${finalAttrs.pname}.svg

      # app.json 决定窗口标题与数据目录，id 变化会让状态文件换位置，也因此决定了桌面入口文件名，
      # 所以固定断言 id，避免上游改 id 后入口与窗口 app_id 静默脱钩。
      grep -q '"id": *"com.huacnlee.disktree"' $app/nsh/app.json

      desktopFile=$out/share/applications/com.huacnlee.disktree.desktop
      test -f "$desktopFile"
      grep -qx 'Exec=${finalAttrs.pname}' "$desktopFile"
      grep -qx 'Icon=${finalAttrs.pname}' "$desktopFile"

      # --version 是最轻的自检路径，不碰 GTK 和 GStreamer。
      $out/bin/${finalAttrs.pname} --version | grep -q '^${finalAttrs.pname} ${finalAttrs.version}'

      # 没有 display 时 GTK 会以非零码退出。用超时兜住，rc >= 124 说明它没自己退出，
      # 即 ELF、loader 或 RPATH 那一层坏了，而不是单纯连不上显示服务器。
      rc=0
      out=$(env -u DISPLAY -u WAYLAND_DISPLAY HOME=$TMPDIR timeout 60 $out/bin/${finalAttrs.pname} 2>&1) || rc=$?
      echo "installCheck: ${finalAttrs.pname} rc=$rc" >&2
      [ -n "$out" ] || out="(无输出)"
      echo "$out" >&2
      if [ "$rc" -ge 124 ]; then
        echo "installCheck: ${finalAttrs.pname} 没能自己退出 (rc=$rc) —— ELF/loader 那一层坏了" >&2
        exit 1
      fi
    '';

    meta = {
      description = "Disk-space explorer that shows your files as a nested treemap";
      longDescription = ''
        Disktree 扫描目录并画成按大小着色的嵌套 treemap, 侧栏列出当前目录的内容和剩余空间,
        支持标记后移到系统回收站或永久删除。原生 GTK4 界面, 扫描器内嵌在主程序里,
        运行时不需要 Python、Node 或 nsh 命令行。
      '';
      homepage = "https://github.com/huacnlee/disktree";
      inherit (rel) downloadPage changelog;
      # 仓库根目录同时有 LICENSE（MIT, Jason Lee）和 LICENSE.nsh（Apache-2.0, Longbridge）:
      # 前者覆盖应用本体，后者覆盖归档内嵌的 nsh 运行时，LICENSE 末尾还注明 macOS 扫描器部分
      # 改编自 tobi/disktree（同样 MIT）。GitHub 因双许可无法给出单一 SPDX，显示为 NOASSERTION。
      # 两者都是自由许可证，因此不标记 unfree。
      license = [lib.licenses.mit lib.licenses.asl20];
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      maintainers = [];
      platforms = ["x86_64-linux"];
      mainProgram = "disktree";
      # 与 installPhase 里的桌面入口文件名一致。
      desktopName = "com.huacnlee.disktree";
    };
  })
