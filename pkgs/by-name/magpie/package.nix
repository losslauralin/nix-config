# magpie —— 给本机每个 AI 编码 agent 挑模型用的桌面应用 (GUI + 网关)。
#
# 上游在 yetone/magpie 的 release 里同时发布源码 tag 和预编译产物 (magpie-linux-amd64 等,
# 另在 yetone/magpie-releases 镜像一份)。本包重打包 Linux 可执行文件, 不在本地构建 Go:
# 上游 Makefile 的 release-linux 要带 gtk3 tag、注入版本号, 还要处理 third_party 里
# 自带 go.mod 的 fork; 二进制是上游自己 CI 出的同一份东西, 直接取更省事。
# 版本、tag、资产名和 hash 都在同目录的 source.json, `just up magpie` 更新。
#
# 二进制是带 cgo 的动态 ELF (GTK3 + WebKitGTK 4.1 + fontconfig), 所以需要 autoPatchelfHook
# 把解释器和 RPATH 指到 store 里的库。已 strip, 无法打源码补丁。
#
# 自更新: 0.1.2946 起上游 internal/update/packaged.go 把 /nix/store/ 认成
# Packaged{Manager: "nix"}, CLI 与 GUI 都会拒绝覆盖自己, 不再需要 store 护栏补丁。
#
# desktop entry: 上游 GUI 启动时经 internal/gui/scheme_linux.go 的 registerScheme()
# 往 $XDG_DATA_HOME 写一份 magpie.desktop 并装图标。它写的 Exec 不是 store 路径:
# internal/appdir/launcher.go 的 Launcher() 把 MAGPIE_EXECUTABLE 指到的 store 路径
# 映射回 PATH/ profile 里的链接, 这样 launcher 不会在 gc 后悬空。wrapper 因此必须
# 设置 MAGPIE_EXECUTABLE, 否则它找不到对应的 profile 链接。
# 包里自带的那份 entry 是首次运行前 launcher 唯一能命中的, Exec 用裸命令名。
{
  lib,
  stdenv,
  callPackage,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  gtk3,
  webkitgtk_4_1,
  fontconfig,
}: let
  rel = callPackage ../../lib/fetchGitHubRelease.nix {} ./source.json;
in
  stdenv.mkDerivation {
    pname = "magpie";
    inherit (rel) version src;

    # 图标固定在 tag v0.1.6462, 不随 version 变动: up-pkgs.py 只更新 source.json 里主产物的
    # hash, 图标 URL 跟着 version 走就会留下过期 hash 把构建打坏。这是上游运行时自己也装的
    # 那张 (internal/gui/icon-256.png, go:embed)。
    icon = fetchurl {
      url = "https://raw.githubusercontent.com/yetone/magpie/v0.1.6462/internal/gui/icon-256.png";
      hash = "sha256-V0N8ZZbgWo/PxC1CiMAwqgDthraf411GTWnXAmFQxwQ=";
    };

    dontUnpack = true;
    # 上游产物已经 strip 过, 不要再动它。
    dontStrip = true;

    nativeBuildInputs = [
      autoPatchelfHook
      makeWrapper
    ];
    buildInputs = [
      gtk3
      webkitgtk_4_1
      fontconfig
    ];

    installPhase = ''
      install -Dm755 $src $out/libexec/magpie/magpie
      install -Dm444 ${./magpie.desktop} $out/share/applications/magpie.desktop
      # hicolor 的 index.theme 只认它声明过的档名, 256x256/apps 在表里。
      install -Dm444 $icon $out/share/icons/hicolor/256x256/apps/magpie.png
    '';

    # GTK 3 与 WebKitGTK 的设置走 GSettings, schema 在 gtk3 里。NixOS 只把系统
    # profile 包的 schema 放进 XDG_DATA_DIRS, store 包不自带就一个也查不到, 而
    # GLib 查不到时不是回退默认值, 是 g_error 直接中止进程 (文件选择框一开就闪退)。
    #
    # MAGPIE_EXECUTABLE 见文件头: 指 wrapper 自己, Launcher() 再把它换成 profile 链接。
    postFixup = ''
      test -d ${gtk3}/share/gsettings-schemas/${gtk3.name}/glib-2.0/schemas

      makeWrapper $out/libexec/magpie/magpie $out/bin/magpie \
        --set MAGPIE_EXECUTABLE $out/bin/magpie \
        --prefix XDG_DATA_DIRS : ${gtk3}/share/gsettings-schemas/${gtk3.name}
    '';

    meta = {
      description = "Pick the model each AI coding agent on your machine uses";
      longDescription = ''
        终端与桌面两用: `magpie` 起桌面应用, 也算网关 (默认 127.0.0.1:3425)。
        本包重打包上游 Linux 预编译产物, 版本由 source.json 记录。
      '';
      homepage = "https://usemagpie.ai/";
      inherit (rel) downloadPage changelog;
      license = lib.licenses.mit;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      mainProgram = "magpie";
      platforms = lib.platforms.linux;
      maintainers = [];
    };
  }
