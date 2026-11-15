# magpie —— 给本机每个 AI 编码 agent 挑模型用的桌面应用。
#
# 上游把构建产物放在单独的 yetone/magpie-releases 仓库 (dmg/zip/exe/裸 ELF),
# 源码在 yetone/magpie (MIT)。这里走源码构建, 理由不是偏好:
#
# 上游那个二进制会自更新。0.1.2946 之前它判断"能不能更新"看的是 Writable(dir) ||
# CanElevate() —— Linux 上 CanElevate() 只是看 PATH 里有没有 pkexec, NixOS 有,
# 于是 store 路径里它也认为可以更新: 默认 6 小时查一次 feed, 拿到新版本后在
# 退出时经 pkexec 覆盖解析出来的那个文件 (wrapProgram 之后是 bin/.magpie-wrapped),
# 那会让这个 path 的内容与 Nix 记录的 hash 不一致 —— 而且重建修不回来: path 名与
# hash 都没变, Nix 认为它已经在了。输入侧没有开关能关掉它, 只有 MAGPIE_UPDATE_FEED
# 能改 feed 地址。
#
# 0.1.2946 起上游自己认 Nix 了: internal/update/packaged.go 的 packagedIn() 把
# /nix/store/ 判成 Packaged{Manager: "nix"}, CLI 的 updateCmd 据此拒绝 (报
# "installed with Nix, which updates it"), GUI 的 placeExe 也先问 PackagedBy 并把
# stuck 标成 "package"。所以自更新那半边不再需要补丁: 原来 update_cli.go 的拒绝
# 分支和 update.go 的 NixStore 辅助两个 hunk 已删。升级时先确认 packaged.go 里那段
# 还在, 没了再把补丁补回来。
#
# stripped 的 Go 二进制 patch 不进去, 源码可以。nix-store-guard.patch 现在只剩一处:
#
# - internal/gui/scheme_linux.go 的 registerScheme(): 它原本在 GUI 启动时往
#   $XDG_DATA_HOME/applications 写一份 desktop entry, Exec 是本进程解析出的 store
#   路径 —— 那是 imperative 工具写进 dotfile 的 store 路径, gc 一收 launcher 里那条
#   就悬空, 而且起不来也就再没法自愈。写文件那段去掉了, 保留后面 xdg-mime default
#   那次调用: 于是 launcher 命中的是包里 share/applications 那份 (Exec=magpie, 裸
#   命令名), 随 profile 走, GC 安全。0.1.1312 起上游在这里又加了 installIcon(),
#   往 $XDG_DATA_HOME/icons 写图标, 一并挡掉了 —— 图标包里已经按 hicolor 分档装好
#   (见 postInstall), 用户目录那份既多余又会盖住包里的。
{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
  pkg-config,
  fontconfig,
  makeWrapper,
  gtk3,
  webkitgtk_4_1,
}:
buildGoModule (finalAttrs: {
  pname = "magpie";
  version = "0.1.3873";

  src = fetchFromGitHub {
    owner = "yetone";
    repo = "magpie";
    tag = "v${finalAttrs.version}";
    hash = "sha256-s8btN9dDJ4mZECRxC13dbS8gbuaZjJ6SjvE6J0P0ENU=";
  };

  vendorHash = "sha256-1uxRG7QOibgmJBx99O5OQmIeCJ5V9zdZmsgGVwaKZbo=";

  # 照上游自己的 recipe (Makefile 的 release-linux): TAGS 在 Linux 上加 gtk3
  # —— wails v3 默认走 GTK4 + WebKitGTK6, 这个 tag 才是 GTK3 + WebKitGTK 4.1;
  # LDFLAGS 把版本号注进 main.version。buildGoModule 已经带 -trimpath。
  tags = ["production" "gtk3"];
  ldflags = ["-s" "-w" "-X main.version=${finalAttrs.version}"];

  # 只构建模块根这一个命令。不给 subPackages 时 buildGoModule 用
  # `find . -name '*.go'` 枚举每个含 Go 文件的目录逐个 go install, 而 0.1.3873 起
  # third_party/jsonschema 是本地 replace 的 fork (go.mod 里
  # `replace ... => ./third_party/jsonschema`), 自带 go.mod —— 它被枚举进去, 却
  # 属于另一个 module, go install 报 "main module (github.com/yetone/magpie)
  # does not contain package .../third_party/jsonschema"。
  #
  # 用 excludedPackages 排掉那一个也能过, 但那是往枚举的排除名单上追加: 上游下次
  # 再放一个自带 go.mod 的目录就再炸一次。本包要说的本来就只是"只产出一个二进制",
  # 上游 Makefile 的 build 目标也正是 `go build ... -o magpie .`。
  subPackages = ["."];

  # cgo 面很小: `#cgo pkg-config: fontconfig`、`gtk+-3.0`, 加 wails v3 的
  # webkit2gtk-4.1。前端是提交进仓库再 go:embed 的, 不需要 node/npm。
  nativeBuildInputs = [
    pkg-config
    makeWrapper
  ];
  buildInputs = [
    fontconfig
    gtk3
    webkitgtk_4_1
  ];

  patches = [./nix-store-guard.patch];

  # 上游的测试是集成测试: 自己起网关、WebDAV 服务器、去 feed 查新版本、下载
  # release, 在构建沙箱里跑不过 (实测 FAIL github.com/yetone/magpie)。上游自己的
  # release workflow 也不跑它 —— Linux 那个 job 构建完是直接启动应用 curl 网关。
  # 要开就把 doCheck 去掉, 然后把失败的用例逐个看一遍。
  doCheck = false;

  # 上游 install.sh 手写的那份 desktop entry 和图标, 并进包本身而不是靠
  # activation script 往外拷。Exec 用裸命令名, 不落 store 路径。
  #
  # 这份 entry 是 launcher 唯一命中的那份: 上游自己往 $XDG_DATA_HOME 写的那份由
  # nix-store-guard.patch 去掉了 (理由见文件开头)。所以 Exec 是裸名这件事是有承重
  # 的 —— 改成 store 路径就等于把 GC 悬空那个坑请回来。
  #
  # 图标按 hicolor 的 index.theme 声明分档装, 不能只装一档。图标查找是按主题的
  # index.theme `Directories=` 那张表逐目录找 <名字>.png 的, 表里没有的档名等于
  # 不存在 —— hicolor 0.18 的表到 512x512@2/apps 为止, 没有 1024x1024/apps。
  # 所以只装 1024x1024 那一档时, `Icon=magpie` 名字对得上、文件却找不到: launcher
  # (Noctalia v5.2.1 的 icon_resolver 就是这样) 里那条只剩空白图标。
  #
  # build/windows 那套是上游 build/icon/gen.go 从 magpie.svg 导出的同一图标的真
  # 尺寸位图 (不是缩出来的假档), 直接对号入座; 1024 那张落在 512x512@2/apps ——
  # 表里 Size=512 / Scale=2, 正是 1024 像素资产的位置。
  postInstall = ''
    install -Dm444 ${./magpie.desktop} $out/share/applications/magpie.desktop

    for size in 16 32 48 64 128 256; do
      install -Dm444 build/windows/icon-$size.png \
        $out/share/icons/hicolor/''${size}x''${size}/apps/magpie.png
    done
    install -Dm444 internal/gui/icon-1024.png \
      $out/share/icons/hicolor/512x512@2/apps/magpie.png
  '';

  # GTK 3 与 WebKitGTK 的设置走 GSettings, schema 在 gtk3 里
  # (org.gtk.Settings.*; GTK 文件选择框要的 org.gtk.Settings.FileChooser 就在
  # 其中)。NixOS 只把系统 profile 包的 schema 放进 XDG_DATA_DIRS, store 包不
  # 自带就一个也查不到, 而本机 /run/current-system/sw/share/gsettings-schemas 是
  # 空的。查不到时 GLib 不回退默认值, 而是 g_error 直接中止进程。
  #
  # 实测 (0.1.1184): 点"选择图片"→ GTK 建文件选择框 → 查 schema 失败 →
  # GLib-GIO-ERROR "No GSettings schemas are installed on the system" → SIGABRT,
  # 进程当场死, 从外面看就是闪退。magpie 在零 schema 下能正常启动 (字体 DPI 它
  # 自己顶了, 上游 #1371), 证明 GTK 对其余 schema 的查找是带判断的, 缺的只这一
  # 个。真再缺哪个, 日志会报出 schema 名, 到时再把对应目录加上。
  #
  # --prefix 而非 --set: 会话自己的 XDG_DATA_DIRS (system profile、用户 profile、
  # flatpak exports) 得留着; schema 查找合并所有目录, 顺序不决定谁胜出。
  postFixup = ''
    # schema 目录按 <pkg>/share/gsettings-schemas/<name> 摆 (glib setup hook 的
    # 布局)。在这里断言而不是相信这个路径: 布局一变, 包装就指向空目录, 下面的
    # 修复会静默失效。
    test -d ${gtk3}/share/gsettings-schemas/${gtk3.name}/glib-2.0/schemas

    wrapProgram $out/bin/magpie \
      --prefix XDG_DATA_DIRS : ${gtk3}/share/gsettings-schemas/${gtk3.name}
  '';

  passthru.updateScript = nix-update-script {};

  meta = {
    description = "Pick the model each AI coding agent on your machine uses";
    longDescription = ''
      终端与桌面两用: `magpie` 起桌面应用, 也算网关 (默认 127.0.0.1:3425)。
      本包由源码构建并带 store 护栏, 覆盖上游的自更新行为; 原因见文件开头的注释。
    '';
    homepage = "https://usemagpie.ai/";
    license = lib.licenses.mit;
    mainProgram = "magpie";
    platforms = lib.platforms.linux;
    maintainers = [];
  };
})
