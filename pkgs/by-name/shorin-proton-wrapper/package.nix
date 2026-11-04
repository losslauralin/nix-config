# shorin-proton-wrapper —— 用 Proton 跑 exe 的简易包装器 (bash CLI + 两个 GTK4 GUI)。
#
# 上游不是软件包而是三个脚本: `shorin-proton-wrapper` 是 bash, `-manager` 与
# `-configure` 是 Python 3 + PyGObject + GTK 4。没有构建系统、没有 release、没有 tag
# —— main 是滚动的。所以走源码安装 (fetchFromGitHub 钉 rev), 版本号按 nixpkgs 对无 tag
# 上游的约定写 `0-unstable-YYYY-MM-DD` (同 nixpkgs 的 thcrap-steam-proton-wrapper)。
# 升级靠手改 rev + hash (故意不接 nix-update), 理由见 `meta` 上面那段。
# 安装布局照上游作者自己在 AUR 维护的 shorin-proton-wrapper-git: 三个 .desktop 进
# share/applications, 图标进 hicolor/512x512/apps。脚本本体比 AUR 多走一层 —— 进
# libexec、bin 放启动器, 原因见下面「NixOS 不是 FHS 宿主」。
#
# 许可证: 仓库里没有 LICENSE 文件。meta.license 取自作者本人的 AUR PKGBUILD
# (`license=('MIT')`, maintainer 就是 SHORiN-KiWATA), 不是从仓库内容推的。
#
# ── 运行环境 ─────────────────────────────────────────────────────────────────
# 上游全篇用裸命令名: bash 脚本里的 `python3` heredoc、`curl`、`tar`、`notify-send`、
# `pasta`、`nsenter`、`flock`; GUI 里的 `icoextract`、`wrestool`、
# `update-desktop-database`、`xdg-open`、`gsettings`。下面 postFixup 那张 PATH 表每一项
# 都对应一个具体调用点。不照抄 AUR 的 depends: 那会把 gamescope 拖成硬依赖, 而
# gamescope / mangohud 在上游是 `command -v` 探测的可选集成, `--prefix PATH` 又不动
# 调用方原有的 PATH —— 宿主上装了就能用, 不该在这里硬化。
#
# 硬依赖里最容易漏的是 `python3` 那一项: 一个 withPackages 出来的解释器同时喂三处 ——
# 两个 GUI 的 `#!/usr/bin/env python3`、bash 脚本里的裸 python3 heredoc、以及上游
# `--doctor` 里那句 `python3 -c 'import gi'` 探针。
#
# GTK4 那半边交给 wrapGAppsHook4: 它把 $out/bin 与 $out/libexec 下每个可执行文件
# (脚本也算) 都包一遍, 顺带写死 GDK_PIXBUF_MODULE_FILE 与 GSETTINGS_SCHEMAS_PATH。
# 手搓这几个变量必漏: pygobject 只传播 pycairo, 不传播 gtk4 / pango / gdk-pixbuf ——
# 所以它们按「GUI 真的 import 了哪些 namespace」显式列在 buildInputs 里。
#
# 但 GI_TYPELIB_PATH 不是 wrapGAppsHook4 自己算出来的, 它只是**转发**:
# `gappsWrapperArgsHook` 里那句 `for v in ... GI_TYPELIB_PATH ...` 读的是构建环境里当时
# 已经存在的值。那个值由 gobject-introspection 的 setup hook 填 —— 而
# wrapGAppsHook4 的 propagatedBuildInputs 只有 makeWrapper (见 nixpkgs
# pkgs/build-support/setup-hooks/wrap-gapps-hook/default.nix), gobject-introspection
# 是它自己的函数参数、不往外传。所以必须自己写进 nativeBuildInputs。
#
# 漏掉的后果是**静默的**: 构建照样成功, GDK_PIXBUF_MODULE_FILE 和
# GSETTINGS_SCHEMAS_PATH 照样有值 (那两个来自各自包的 setup hook), 只有
# GI_TYPELIB_PATH 是空的, hook 于是什么都不加。实测过一次: 上游 `--doctor` 报
# `GTK 4 Python missing`, 而 `PyGObject ok gi` —— 因为 `import gi` 不需要 typelib,
# `gi.require_version("Gtk","4.0")` 才需要。隔离探针里打印出来的
# `GI_TYPELIB_PATH=UNSET` 就是它。补上这一项之后同一个探针报
# `PROBE-import-Gtk=OK` (连 Gdk / Gio / GLib / Pango 一起), 且不需要 LD_LIBRARY_PATH。
# nixpkgs 自己的 wrapGAppsHook 测试用例也写着这个形态:
# `nativeBuildInputs = [ gobject-introspection wrapGAppsHook3 ]`,
# 注释是 "Testing cooperation with gobject-introspection setup hook, which should
# populate GI_TYPELIB_PATH variable with paths to typelibs among the derivation's
# dependencies."
#
# `glib` 同时出现在 buildInputs 和 PATH 表里: 前者要它那三个 typelib (GObject/Gio/GLib
# 都在 GUI 的 import 行上), 后者要 `gsettings` 这个可执行文件 (管理器问 GNOME 深浅色)。
#
# ── NixOS 不是 FHS 宿主, 三个入口都要先进 steam-run ──────────────────────────
# 症状 —— 从会话/桌面直接跑, `--init` 建不出 prefix:
#     pressure-vessel-wrap[73569]: E: Child process exited with code 1:
#         bwrap: execvp true: No such file or directory
#     shorin-proton-wrapper: failed to initialize prefix: /home/loss/.proton (exit 1)
# 不是本包的问题: 绕过 wrapper 直接调 Steam Linux Runtime 的 entry point 就复现同一句
#     "$SLR/_v2-entry-point" --verb=run -- /bin/true
# 开 STEAM_LINUX_RUNTIME_VERBOSE=1 能看到 pressure-vessel 自己打印的那句开工自检:
#     srt-bwrap --ro-bind /etc /etc --ro-bind-try /bin /bin --ro-bind-try /lib /lib …
#       --ro-bind /usr /usr --ro-bind-try /gnu/store /gnu/store
#       --ro-bind-try /nix/store /nix/store --bind /proc /proc --dev-bind /dev /dev 'true'
# 它把宿主那套 FHS 目录挂进一个临时名字空间, 然后 execvp("true") —— bwrap 是 C 程序,
# 只认真文件。而 NixOS 上 /usr/bin 只有 env、/bin 只有 sh、/sbin 整个不存在 (`command -v
# true` 在那份 PATH 下只打印 `true`, 那是 bash 内建, 不是文件), 所以找不到。那份 PATH 是
# pressure-vessel-unruntime:70 换成的 FHS 默认值; 上游在同一个文件 86-88 行留了
# SYSTEM_PATH 这个开关 (steam.sh:135 就是这么用的), 补上确实能过这一关, 但只是把坑往后
# 推一步 —— 下一次死在组装图形栈那步:
#     x86_64-linux-gnu-capsule-capture-libs: error: code 2:
#         open "/var/cache/ldconfig/ld.so.cache": No such file or directory
# NixOS 没有 ldconfig, 也就没有 pressure-vessel 期望宿主提供的那份缓存。一句话:
# pressure-vessel 要一个像发行版的宿主, 而 NixOS 不是。
#
# nixpkgs 为此提供的正是 steam-run —— Steam 自己就跑在这个 FHS 环境里 (系统 profile 上
# 就有: /run/current-system/sw/bin/steam-run)。上游没有这个概念 —— steam-run 是 nixpkgs
# 的东西, 上游假定宿主本来就是 FHS 发行版, 所以它一行都不用写; 这是本包在 NixOS 这一层
# 补的。而给「要 FHS 环境的程序」套 steam-run 正是 nixpkgs 的既有做法, 有文档也有先例:
#   doc/packages/steam.section.md: "The FHS-compatible chroot used for Steam can also be
#     used to run other Linux games that expect a FHS environment … steam-run ./foo"
#   pkgs/by-name/it/itch: `makeWrapper ${steam-run}/bin/steam-run $out/bin/itch --add-flags …`
#   pkgs/by-name/st/steam-tui: `exec ${steam-run}/bin/steam-run $out/bin/.steam-tui-unwrapped`
# (同类的还有 steamcmd、playonlinux、bs-manager、xivlauncher、me3、rimsort、olympus。
# steam-run 自己就是 pkgs/by-name/st/steam 里的 `buildRuntimeEnv { pname = "steam-run"; }`
# —— Steam 那套 FHS 环境换个 runScript, 所以复用它 = 让 SLR 跑在它本来就为之设计的那个
# 环境里。另一条合法路线是像 nixpkgs 的 bottles、lutris 那样自建 buildFHSEnv, 代价是那份
# 库清单与图形栈 provider 得自己维护。)
#
# 实测同一个调用换到它里面:
#     steam-run "$SLR/_v2-entry-point" --verb=run -- /bin/true   → 退出码 0
# 容器正常起来。所以 $out/bin 那三个入口不再是脚本本身, 而是「exec steam-run, 再跑
# $out/libexec 里那个真脚本」的启动器 (三个 .desktop 的 Exec= 都是裸命令名, 解析到
# $out/bin 这层, 所以双击那条路也走同一个启动器)。真脚本放 libexec 是因为
# wrapGAppsHook4 的 targetDirs 同时含 $prefix/bin 与 $prefix/libexec (见
# pkgs/build-support/setup-hooks/wrap-gapps-hook/wrap-gapps-hook.sh), 放那儿照样被包上
# PATH 与 GI_TYPELIB_PATH; 而且三个脚本仍旧是同一个目录里的兄弟 —— 管理器的
# resolve_sibling 取的是「运行脚本旁边的同名文件」, 靠的正是这一点。管理器自己已经跑在
# FHS 环境里, 它拉起的兄弟进程会继承那个环境, 不必再套一层。
#
# ── pasta 要新到知道 --no-pidns ──────────────────────────────────────────────
# `--netns on` 起独立网络会话时, 上游跑的是
#     pasta --config-net --ns-mac-addr "$mac" -T auto -f --no-pidns -- ...
# 而 `--no-pidns` 是 pasta 上游 2026-09-25 才加的 (随 release 2026_09_25.df90211),
# 本仓库 flake.lock 里两份 nixpkgs 的 passt 都停在 2026_07_16.090d739 —— 于是会话起不来:
#     pasta: unrecognized option '--no-pidns'
#     shorin-proton-wrapper: 独立网络会话没能启动，见日志：…/session-<id>.log
# 缺的只有这一个选项: 它前面的 `--config-net` / `--ns-mac-addr` / `-T auto` / `-f` 都被
# 那份老 pasta 接受, getopt 就卡在这一处。所以下面把 passt 钉到已知含该选项的 release,
# 只改 version 与 src —— nixpkgs 的 passt 没有 patches, 版本之外没有别的假设; 上游脚本
# 假定宿主是滚动的发行版, 这个 pin 就是本包在 NixOS 这层补的时间差。
#
# 删掉它的条件: nixpkgs 的 passt >= 2026_09_25 (当时 bot PR #547950 已全绿待合)。
# 那时本地那份就是多余的, 而且会挡住后续升级。
#
# ── 唯一改上游行为的地方 ────────────────────────────────────────────────────
# 管理器的「导出程序到 Linux 应用菜单」把 Exec= 写成 resolve_sibling 解析出的绝对路径
# (`export_app(..., self.wrapper, ...)`)。从 profile 启动时那就是 /nix/store/... ——
# 正是 AGENTS.md「Pitfalls」记的那类问题: imperative 工具写进 dotfile 的 store 路径,
# 包一升级旧路径被 gc, 之前导出的菜单项就变成悬空快捷方式 (magpie 当初为同一件事打过
# 补丁)。这里只改流向 export 的那一个值, `resolve_sibling` 本身不动 —— 执行路径用绝对
# 路径没问题, 上游自己也有裸命令名的 fallback, 而 `shorin-proton-wrapper` 本来就在会话
# PATH 上。
{
  lib,
  stdenv,
  # 三个入口的启动器: NixOS 上跑 Steam Linux Runtime 需要它 —— 见文件头「NixOS 不是
  # FHS 宿主」。Nix 的标识符允许连字符, 所以这个属性名能直接当参数名。
  steam-run,
  fetchFromGitHub,
  # 见文件头「pasta 要新到知道 --no-pidns」——只用它取那份更新的 passt 快照。
  fetchurl,
  makeWrapper,
  # 要的是它的 setup hook, 不是它的可执行文件 —— 见文件头。
  gobject-introspection,
  wrapGAppsHook4,
  python3,
  # GUI 的 import 面: 每个 namespace 都要有自己那份 typelib。
  gtk4,
  gdk-pixbuf,
  glib,
  pango,
  # 只有 schema, 没有可执行文件: gsettings 要能答出 color-scheme。
  gsettings-desktop-schemas,
  # 运行时工具, 逐项对应脚本里的调用点。
  bash,
  coreutils,
  gnugrep,
  gnused,
  gawk,
  findutils,
  curl,
  wget,
  gnutar,
  util-linux, # flock / nsenter / unshare
  iproute2, # ip (独立网络的网关地址)
  procps, # pgrep
  passt, # pasta (--netns); 实际进 PATH 的是下面那份 override
  libnotify, # notify-send
  icoextract, # 管理器缩略图
  icoutils, # wrestool, icoextract 的兜底
  xdg-utils, # xdg-open
  xdg-user-dirs, # xdg-user-dir (--download 的默认落点)
  desktop-file-utils, # update-desktop-database
}: let
  python = python3.withPackages (ps: [
    ps.pygobject3
    ps.pillow
  ]);

  # 见文件头「pasta 要新到知道 --no-pidns」。命名带撇是因为 Nix 的 let 是递归的:
  # 写成 `passt = passt.overrideAttrs …` 会让 RHS 里的 `passt` 指向自己 —— 无限递归。
  passtVersion = "2026_10_02.cba3570";
  passt' = passt.overrideAttrs (_: {
    version = passtVersion;
    src = fetchurl {
      url = "https://passt.top/passt/snapshot/passt-${passtVersion}.tar.gz";
      hash = "sha256-e4GJKxBwUh7SF95nLNzkPXo3Q25vhQzQTytjkZrEhLY=";
    };
  });

  # 见文件头: 每一项对应脚本里一个具体调用点, 抽出来是为了 preFixup 那行插值读得清。
  runtimePath = lib.makeBinPath [
    bash
    coreutils
    gnugrep
    gnused
    gawk
    findutils
    curl
    wget
    gnutar
    util-linux
    iproute2
    procps
    passt'
    libnotify
    icoextract
    icoutils
    xdg-utils
    xdg-user-dirs
    desktop-file-utils
    glib
    python
  ];
in
  stdenv.mkDerivation {
    pname = "shorin-proton-wrapper";
    version = "0-unstable-2026-10-12";

    src = fetchFromGitHub {
      owner = "SHORiN-KiWATA";
      repo = "proton-wrapper";
      rev = "567745787b037ed9de580ee9e4f364357d8f9673";
      hash = "sha256-GIKDd3igDiDZHgQO4lvHn+FejouUNQrRcVXqmOoms+g=";
    };

    nativeBuildInputs = [
      makeWrapper
      # 只为了它的 setup hook: 缺了它 GI_TYPELIB_PATH 在 preFixup 时是空的, 见文件头。
      gobject-introspection
      wrapGAppsHook4
    ];

    buildInputs = [
      gtk4
      gdk-pixbuf
      glib
      pango
      gsettings-desktop-schemas
    ];

    # 没有构建系统, 只是装脚本 (同 aghub)。
    dontConfigure = true;
    dontBuild = true;

    # 见文件头「唯一改上游行为的地方」。
    postPatch = ''
      substituteInPlace shorin-proton-wrapper-manager \
        --replace-fail \
        'export_app(self.current_prefix(), app, self.wrapper, display_name)' \
        'export_app(self.current_prefix(), app, "shorin-proton-wrapper", display_name)'
    '';

    installPhase = ''
      runHook preInstall

      # 真脚本进 libexec, $out/bin 留给 steam-run 启动器 —— 见文件头「NixOS 不是 FHS
      # 宿主」。三个必须放同一个目录, 管理器的 resolve_sibling 才找得到兄弟。
      install -Dm755 shorin-proton-wrapper \
        $out/libexec/shorin-proton-wrapper/shorin-proton-wrapper
      install -Dm755 shorin-proton-wrapper-manager \
        $out/libexec/shorin-proton-wrapper/shorin-proton-wrapper-manager
      install -Dm755 shorin-proton-wrapper-configure \
        $out/libexec/shorin-proton-wrapper/shorin-proton-wrapper-configure

      # 三个 .desktop 的 Exec= 都是裸命令名 (`shorin-proton-wrapper %f`), 解析到 $out/bin
      # 这一层, 所以双击和命令行走的是同一个启动器。
      for name in \
        shorin-proton-wrapper \
        shorin-proton-wrapper-manager \
        shorin-proton-wrapper-configure; do
        makeWrapper ${steam-run}/bin/steam-run "$out/bin/$name" \
          --add-flags "$out/libexec/shorin-proton-wrapper/$name"
      done

      install -Dm644 shorin-proton-wrapper-manager.desktop \
        $out/share/applications/shorin-proton-wrapper-manager.desktop
      install -Dm644 shorin-proton-wrapper-run-windows-program.desktop \
        $out/share/applications/shorin-proton-wrapper-run-windows-program.desktop
      install -Dm644 shorin-proton-wrapper-windows-program-configure.desktop \
        $out/share/applications/shorin-proton-wrapper-windows-program-configure.desktop

      install -Dm644 icons/shorin-proton.png \
        $out/share/icons/hicolor/512x512/apps/shorin-proton.png

      runHook postInstall
    '';

    # 文件头那个静默失效的构建期断言。installCheckPhase 在 fixup 之前跑, 所以它测的
    # 正是「会被烘进包装脚本的那个环境」: 少了 gobject-introspection 时, 这里是唯一
    # 会失败的地方 —— 否则要等真机上 `--doctor` 报 `GTK 4 Python missing` 才发现。
    # 五个 namespace 都点名, 因为 GUI 的 import 行上就是这五个。
    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck

      ${python}/bin/python3 -c '
      import gi
      gi.require_version("Gtk", "4.0")
      from gi.repository import Gdk, Gio, GLib, Gtk, Pango
      '

      runHook postInstallCheck
    '';

    preFixup = ''
      # gappsWrapperArgs 会被套到 $out 下每个可执行文件上 (hook 的 targetDirs 是 bin 和
      # libexec), 所以 $out/bin 那三个启动器也会被包一遍 —— 多余但无害; 真正必须拿到
      # 这张表的是 libexec 里的真脚本, 它们在 FHS 环境里跑, store 里那份 python 和
      # 那些工具只能靠这条 PATH 进来。
      gappsWrapperArgs+=(--prefix PATH : ${runtimePath})
    '';

    # 故意不写 passthru.updateScript —— 升级路径是手改这里的 rev + hash, 同 gf / piliplus。
    # 理由不是"上游没有版本"这一条 (真要给, `--version=branch` 能按 commit 日期造出
    # `0-unstable-<date>`), 而是这个包是照着**某一个 commit** 的手术写的: 三份脚本名与三个
    # .desktop 名写死在 installPhase, postPatch 的 --replace-fail 咬住 export_app 那一行,
    # preFixup 的 PATH 表逐项对应那版脚本里的调用点。让 nix-update 把 HEAD 搬进来 = 这些
    # 假设一起被搬走, 运气好是 --replace-fail 炸掉, 运气差是 NixOS 那层手术静默失配。
    # 升级时照旧复核文件头点名的那些地方 (pressure-vessel 的 SYSTEM_PATH 那段、steam-run
    # 启动器、PATH 表), 再改 rev。这也意味着 `just up shorin-proton-wrapper` 会说不认识。

    meta = {
      description = "Wrapper that makes running Windows executables with Proton feel like a double-click";
      homepage = "https://github.com/SHORiN-KiWATA/proton-wrapper";
      license = lib.licenses.mit;
      platforms = lib.platforms.linux;
    };
  }
