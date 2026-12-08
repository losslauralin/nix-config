# Omamail 是用 Rust + NSH 编写的桌面邮件客户端，源码在 https://github.com/huacnlee/omamail。
# 这里重打包上游发布的 Linux .tar.gz，不采用源码构建：
#   - 上游用 longbridge/nsh 的 `nsh package linux` 产物发布，除 ELF 运行时外还有 NSH 编译出的
#     bundle.nshc、app.json 和资源目录，从源码复现需要一整套 bun + nsh 工具链和 CI 私有的
#     Google OAuth client（见上游 .github/workflows/release.yml），无法用单个 fetchFromGitHub 还原。
#   - 归档已经包含 desktop 入口和图标，dpkg/appimage 那套额外步骤都不需要。
#
# 目录结构与 eta-desktop 相同（都是 nsh 的 package_linux 输出），关键点是**可执行文件必须和 nsh/ 同目录**：
# nsh 的 Linux runner 用 current_exe 的父目录找 nsh/bundle.nshc 与 nsh/assets（longbridge/nsh
# crates/nsh-linux-app/src/lib.rs 的 setup()），资源不在别处查找，也不读 XDG_DATA_DIRS。
# 因此二进制装在 $out/libexec/omamail/Omamail，nsh/ 放在它旁边，$out/bin/omamail 只是 makeWrapper
# 生成的启动脚本；wrapper 最终 exec 的是 libexec 里的真二进制，/proc/self/exe 仍指向原目录，
# 资源解析不受影响。若把二进制直接放 $out/bin 再由 wrapper 包裹，makeWrapper 会把原文件改名为
# .Omamail-wrapped，父目录里没有 nsh/，启动即报 "cannot read the app bundle"。
#
# 自更新：nsh.json 的 updater 用完整归档替换应用目录，Nix store 只读，这一步必然失败且不影响已装版本。
# 升级走 `just up omamail`（source.json 由 release 元数据维护）。Omarchy 专用的 Hyprland 快捷键
# 改写和 mailto 默认项由应用设置页触发，属于运行期状态，不在本包内配置。
{
  lib,
  stdenv,
  callPackage,
  makeWrapper,
  autoPatchelfHook,
  cairo,
  desktop-file-utils,
  fontconfig,
  glib,
  graphene,
  gsettings-desktop-schemas,
  gtk4,
  harfbuzz,
  pango,
  xdg-utils,
}: let
  rel = callPackage ../../lib/fetchGitHubRelease.nix {} ./source.json;
  # GTK4 和 GNOME 的 schema 只提供编译后的文件，没有 soname 可链接，因此不进 buildInputs。
  # 应用通过 org.gnome.desktop.interface 跟随系统主题与字体缩放，GTK4 自身也读 org.gtk.gtk4.Settings。
  schemaDirs = [
    "${gtk4}/share/gsettings-schemas/${gtk4.name}"
    "${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}"
  ];
in
  stdenv.mkDerivation {
    pname = "omamail";
    inherit (rel) version src;

    nativeBuildInputs = [
      autoPatchelfHook
      makeWrapper
    ];

    # 全部是 ELF 的 NEEDED 依赖：ldd 实测 libharfbuzz、libfontconfig、libpango(ft2/cairo)、
    # libgobject/libglib/libgio、libcairo、libgtk-4 和 libgraphene，由 autoPatchelfHook 补齐 interpreter 与 rpath。
    # X11、wayland、libepoxy、gdk-pixbuf 等传递依赖由 gtk4 带进来，不需要重复列出。
    buildInputs = [
      cairo
      fontconfig
      glib
      graphene
      gtk4
      harfbuzz
      pango
    ];

    # 归档只有一个顶层目录 Omamail/，解包后即 sourceRoot，里面的 nsh/ 和图标随目录一起拷贝。
    installPhase = ''
      runHook preInstall

      app=$out/libexec/omamail
      install -Dm755 Omamail $app/Omamail
      cp -a nsh $app/nsh

      # 上游归档里的入口写的是相对的 Exec=Omamail，改写成 wrapper 的绝对路径。
      # 这里不加 URL 字段码：上游 install.sh 也不加，mailto 由应用设置页写自己的隐藏入口
      # dev.huacnlee.omamail.mailto.desktop（Exec 带 %u）处理，可见入口不声明 MimeType。
      desktopFile=$out/share/applications/dev.huacnlee.omamail.desktop
      install -Dm444 dev.huacnlee.omamail.desktop "$desktopFile"
      # 先断言上游字段未变，再改写 Exec，避免上游换写法后静默产出启动不了的入口。
      grep -qx 'Exec=Omamail' "$desktopFile"
      grep -qx 'Icon=dev.huacnlee.omamail' "$desktopFile"
      grep -qx 'StartupWMClass=dev.huacnlee.omamail' "$desktopFile"
      sed -i "s|^Exec=Omamail$|Exec=$out/bin/omamail|" "$desktopFile"

      # 上游只有一张 256x256 图标，按实际尺寸装到对应目录，不伪造更大尺寸。
      # 图标名用应用 ID（与可执行文件名不同），否则 Wayland 合成器按 <app_id>.desktop
      # 找到窗口却取不到图标。
      install -Dm444 dev.huacnlee.omamail.png $out/share/icons/hicolor/256x256/apps/dev.huacnlee.omamail.png
      install -Dm444 dev.huacnlee.omamail.metainfo.xml $out/share/metainfo/dev.huacnlee.omamail.metainfo.xml

      runHook postInstall
    '';

    postFixup = ''
      # 两条 test -d 在构建期确认 schema 目录布局，防止上游客名或 nixpkgs 布局变更后 wrapper 指向空目录而静默失效。
      test -d ${gtk4}/share/gsettings-schemas/${gtk4.name}/glib-2.0/schemas
      test -d ${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}/glib-2.0/schemas

      # 设置页的「设为默认邮件客户端」用 Command::new 调 xdg-mime 与 xdg-settings，
      # 并在写入口后调 update-desktop-database 刷 MIME 缓存；两者都靠 PATH 解析，
      # 缺了只会静默失败（应用侧对这些调用做了 `let _ =`）。这里显式加入，
      # 不依赖系统 profile 恰好装了 xdg-utils。
      # 用 --prefix 而不是 --set，保留会话自己的 XDG_DATA_DIRS 以便继续查找其他 schema 与图标。
      makeWrapper $out/libexec/omamail/Omamail $out/bin/omamail \
        --prefix XDG_DATA_DIRS : ${lib.concatStringsSep ":" schemaDirs} \
        --prefix PATH : ${lib.makeBinPath [xdg-utils desktop-file-utils]}
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      app=$out/libexec/omamail

      # nsh 的资源查找路径是「可执行文件旁边」，所以断言它们与二进制同级，而不是装在别处。
      test -x "$app/Omamail"
      test -f "$app/nsh/app.json"
      test -f "$app/nsh/bundle.nshc"
      test -d "$app/nsh/assets"
      # app.json 的 id 必须和 desktop 文件名、图标名一致，否则窗口图标与 mailto 入口都会对不上。
      grep -q '"id":"dev.huacnlee.omamail"' "$app/nsh/app.json"
      test -f "$out/share/applications/dev.huacnlee.omamail.desktop"
      grep -qx "Exec=$out/bin/omamail" "$out/share/applications/dev.huacnlee.omamail.desktop"
      test -f "$out/share/icons/hicolor/256x256/apps/dev.huacnlee.omamail.png"

      # 无 display 时必须在读不到 bundle 之前就退出，且不能挂在超时上。
      # 读不到资源时 nsh 的报错是 "cannot read the app bundle in <dir>"，因此同时断言它没有出现。
      export HOME=$(mktemp -d)
      rc=0
      output=$(timeout 60 $out/bin/omamail 2>&1) || rc=$?
      echo "installCheck: omamail rc=$rc" >&2
      echo "$output" >&2
      if [ "$rc" -ge 124 ]; then
        echo "installCheck: omamail 没能自己退出 (rc=$rc)" >&2
        exit 1
      fi
      if printf '%s' "$output" | grep -q 'cannot read the app bundle'; then
        echo "installCheck: nsh 找不到自己的 bundle.nshc —— 资源没有放在可执行文件旁边" >&2
        exit 1
      fi
    '';

    meta = {
      description = "Desktop mail client for Gmail, HEY and IMAP, written in Rust with NSH";
      longDescription = ''
        Omamail 在一个 GTK4 原生窗口里收发 Gmail、HEY 与通用 IMAP 邮件,
        支持日历邀请、多账号与本地缓存。本包重打包上游发布的 Linux .tar.gz。
      '';
      homepage = "https://github.com/huacnlee/omamail";
      inherit (rel) downloadPage changelog;
      # 应用本体是 MIT；内嵌的 longbridge/nsh 运行时是 Apache-2.0。
      license = [lib.licenses.mit lib.licenses.asl20];
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      platforms = ["x86_64-linux"];
      mainProgram = "omamail";
      desktopName = "dev.huacnlee.omamail";
    };
  }
