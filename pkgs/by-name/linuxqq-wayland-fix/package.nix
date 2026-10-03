# linuxqq-wayland-fix —— 修 Linux QQ 以 Wayland 运行时屏幕共享 / 剪贴板 / 截图闪退。
#
# 本地 fork, 不是 nixpkgs 包。只因为上游 v0.2.13 (= 282424f0) 的 nix/package.nix
# 自身构建不过:
#
#   postFixup 用 `--replace-fail` 硬匹配启动器源码里的
#       local qqbin=/opt/QQ/qq offs
#   但上游在同一版里把该行改成了 `local qqbin offs` + 新的 qq_runtime_exe()
#   (commit 7557313 "launcher: --doctor supports linuxqq-appimage"),
#   没有同步打包补丁 → 构建期 substituteStream 报 "pattern ... doesn't match"。
#   上游 CI (.github/workflows/release.yml) 只跑 packaging/build.sh 出 deb/rpm/arch,
#   整个仓库没有构建 nix 包的 job, 所以坏包随 v0.2.13 tag 一起发了出去。
#
# 与上游 nix/package.nix 的差异只有一处: 上面那个失配的 --replace-fail 改为匹配
# 282424f0 里真实存在的 `qq_runtime_exe()` 回退行 (意图相同: 让 --doctor 在
# NixOS 上没有 /opt/QQ 时也能找到 QQ 的安装根)。其余 NixOS delta
# (dlopen 库搜索路径 / EGL_PLATFORM / VK_DRIVER_FILES / QQ_WAYLAND_FIX_QQ) 原样保留。
#
# 升级上游时: 改 rev / version / hash, 然后重新核对下面每一个 --replace-fail 是否
# 仍能匹配到源码。失配会让构建直接失败, 不会静默产出坏包 —— 这是有意的。
{
  lib,
  stdenv,
  fetchFromGitHub,
  makeWrapper,
  pkg-config,
  wayland-scanner,
  nix-update-script,
  glib,
  libx11,
  wayland,
  libpulseaudio,
  pipewire,
  libva,
  # 启动器脚本与 --doctor 运行时要用的小工具: pgrep / busctl / wayland-info / od / xargs…,
  # 从应用菜单启动时它们不一定在 PATH 里, wrap 的时候补上。
  coreutils,
  findutils,
  gawk,
  gnugrep,
  gnused,
  procps,
  systemd,
  wayland-utils,
  # 被修复的 QQ (上游启动器会 exec 它)。
  # 名字刻意不叫 qq: callPackage 会把 pkgs 里的同名属性自动填进来, 而 pkgs.qq 正好存在
  # (unfree), 默认值就永远用不上。null = 不 bake, 启动器退回自己在 PATH 里找
  # linuxqq / qq, 或者读用户设置的 QQ_WAYLAND_FIX_QQ。
  qqPackage ? null,
}: let
  runtimeTools = [
    coreutils
    findutils
    gawk
    gnugrep
    gnused
    procps # pgrep: --doctor 检查 QQ 是否被注入
    systemd # busctl、systemctl: --doctor 检查 portal 与 clipsync
    wayland-utils # wayland-info: --doctor 检查 data-control 协议
  ];
in
  stdenv.mkDerivation (finalAttrs: {
    pname = "linuxqq-wayland-fix";
    version = "0.2.13";

    src = fetchFromGitHub {
      owner = "SHORiN-KiWATA";
      repo = "linuxqq-wayland-fix";
      # = tag v0.2.13 (= 上游默认分支当前 HEAD)。pin rev 而不是 tag, 免得 tag 被重打。
      rev = "282424f0db8828164b9c05ace6d361e418fba634";
      hash = "sha256-rKgVJXZ7fz+ZHC5SIFHa1XSrE4+7+cgXpCw9DfqRppE=";
    };

    nativeBuildInputs = [
      makeWrapper
      pkg-config
      wayland-scanner
    ];

    buildInputs =
      [
        glib
        wayland
        libx11
      ]
      # 上游只用 libpulse / libpipewire 的头文件, 注入库运行时不链接它们, 所以这里只取
      # dev 输出。(libpipewire 的运行库在 postFixup 里通过 LD_LIBRARY_PATH 交给 QQ 进程。)
      ++ map lib.getDev [
        libpulseaudio
        pipewire
      ];

    # 上游 Makefile 的 PREFIX 决定 bin/、lib/linuxqq-wayland-fix/、share/ 的落点;
    # 启动器里的 @LIBEXECDIR@ 在安装时展开成 store 里的绝对路径。
    makeFlags = [
      "VERSION=${finalAttrs.version}"
      "PREFIX=${placeholder "out"}"
    ];

    buildPhase = ''
      runHook preBuild
      make $makeFlags
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      make install $makeFlags
      runHook postInstall
    '';

    postFixup = ''
          # 菜单里的 Exec 用绝对路径, profile 不在 PATH 里也能启动。
          substituteInPlace $out/share/applications/linuxqq-wayland-fix.desktop \
            --replace-fail 'Exec=linuxqq-wayland-fix' "Exec=$out/bin/linuxqq-wayland-fix"

          # 下面三个补丁只改装出来的运行时脚本 (上游的 linuxqq-wayland-fix.in), 不动仓库源码。
          #
          # 1. 上游用 `compgen -G` 判断有没有崩溃记录。compgen 属于 bash 的可编程补全内建,
          #    nix 构建出的非交互 bash 没编译它 (实测 bash-5.3p15 里 `compgen` 退出码 127,
          #    "command not found"), 而 keep_crash_records 每次启动前都会调用。
          #    换成等价的 ls 判断。
          substituteInPlace $out/bin/linuxqq-wayland-fix \
            --replace-fail 'compgen -G "$QQ_CRASH_DIR/tomb_*.txt" >/dev/null || return 0' \
            'ls "$QQ_CRASH_DIR"/tomb_*.txt >/dev/null 2>&1 || return 0'

          # 2. QQ 装在 store 里, 没有 /opt/QQ, --doctor 的「QQ 内部实现」与共享防闪退
          #    特征码检查会全部找不到目录。QQ_WAYLAND_FIX_QQ_ROOT 由下面的 wrapper 指向
          #    store 里的 .../opt/QQ; 没设这个变量时保持上游的 /opt/QQ 行为。
          #
          #    ★ 这里是相对上游修掉的那一处。上游补的是启动器旧版里的
          #      `local qqbin=/opt/QQ/qq offs`; 282424f0 已经把查找逻辑收进
          #      qq_runtime_exe(), 所以改成补它的回退行, 意图不变。
          substituteInPlace $out/bin/linuxqq-wayland-fix \
            --replace-fail 'elif [[ -d /opt/QQ/resources/app ]]; then' \
            'elif [[ -d "''${QQ_WAYLAND_FIX_QQ_ROOT:-/opt/QQ}/resources/app" ]]; then' \
            --replace-fail '        echo /opt/QQ/resources/app' \
            '        echo "''${QQ_WAYLAND_FIX_QQ_ROOT:-/opt/QQ}/resources/app"' \
            --replace-fail '    [[ -x /opt/QQ/qq ]] && echo /opt/QQ/qq' \
            '    [[ -x "''${QQ_WAYLAND_FIX_QQ_ROOT:-/opt/QQ}/qq" ]] && echo "''${QQ_WAYLAND_FIX_QQ_ROOT:-/opt/QQ}/qq"'

          # 3. 上游在 PATH 里只找 linuxqq (AppImage 包的命令名)。nixpkgs 的 QQ 命令叫 qq,
          #    加上它, 这样没 bake QQ 路径时 (qqPackage = null) 启动器仍能从 PATH 找到它。
          substituteInPlace $out/bin/linuxqq-wayland-fix \
            --replace-fail '    elif command -v linuxqq >/dev/null 2>&1; then
              command -v linuxqq
      ' \
            '    elif command -v linuxqq >/dev/null 2>&1; then
              command -v linuxqq
          elif command -v qq >/dev/null 2>&1; then
              command -v qq
      '

          # LD_LIBRARY_PATH: QQ 的 resources/app/avsdk/broadcast-core.so 是
          #   dlopen("libpipewire-0.3.so.0") + dlsym("pw_context_connect_fd") 取 PipeWire 的,
          #   它自己的 RUNPATH 与 QQ bundle 里都没有 libpipewire。Debian/Arch 上 /usr/lib 本来
          #   就在默认搜索路径里, 所以上游没管; NixOS 没有全局库目录、ld.so.cache 里也没有,
          #   dlopen 直接失败 → Wayland 采集分支起不来 (屏幕共享不弹 portal、对方无画面)。
          #
          # EGL_PLATFORM: NixOS 的 glvnd 在没有任何平台提示时, 会把
          #   eglGetDisplay(EGL_DEFAULT_DISPLAY) 交给 Mesa 厂商应答; Mesa 驱动不了 NVIDIA
          #   闭源驱动, 只能退化成 llvmpipe 软件渲染。显式声明 Wayland 平台后由驱动的 EGL
          #   应答, 实测同样的共享 CPU 从 ~500% 降到 ~20-80%。只在 Wayland 会话里设, 且不覆盖
          #   用户已设的值。(AMD/Intel 上 Mesa 能直接驱动硬件, 这条基本是空操作。)
          #
          # VK_DRIVER_FILES: 让上游启动器的 Vulkan 探测在 NixOS 上也能命中。它只看
          #   VK_DRIVER_FILES / VK_ICD_FILENAMES、/usr/share/vulkan/icd.d、/etc/vulkan/icd.d、
          #   XDG_DATA_HOME 下的 icd.d, 而 NixOS 的 ICD 在 /run/opengl-driver/share/vulkan/icd.d,
          #   于是永远探测不到、拿不到 --use-angle=vulkan (能避开部分设备上观看共享花屏)。
          #   用户自己设过就不动, 不想要可以 QQ_WAYLAND_FIX_ANGLE=off。
          #
          # /run/opengl-driver/lib 追加到 LD_LIBRARY_PATH 末尾: NixOS 把各家硬件编解码库聚合在
          #   这里 (NVIDIA 的 libnvidia-encode/libnvcuvid/libcuda、AMD 的 libamfrt64.so.1、
          #   Intel 的 libmfx.so.1 …)。broadcast-core.so 与系统 ffmpeg 的 libavcodec 都用裸名
          #   dlopen 这些库。放末尾而不是开头: 该目录顶层没有 libGL/libEGL/libgbm/libvulkan
          #   这些加载器, 放末尾既让厂商库兜底命中, 又不会遮蔽前面的 store/系统库。
          #
          # libva: broadcast-core.so 还会 dlopen("libva.so") 走 VA-API, 而 NixOS 的
          #   /run/opengl-driver/lib 里不一定有它。nixpkgs 的 libva 编译时已把驱动目录设为
          #   /run/opengl-driver/lib/dri (radeonsi / iHD / nvidia / nouveau / r600 …),
          #   所以补上它之后 AMD/Intel 的硬编解码与 NVIDIA 的 nvidia-vaapi-driver 都能直接用。
          #
          # QQ_WAYLAND_FIX_QQ: 指向 pkgs.qq 的启动脚本 (它自己处理 libssh2 预加载、
          #   gsettings / GIO 模块、auto-update 关闭等 NixOS 上必需的运行环境)。
          # QQ_WAYLAND_FIX_QQ_ROOT: 上面第 2 个补丁用来定位 QQ 安装根。
          wrapProgram $out/bin/linuxqq-wayland-fix \
            --prefix PATH : ${lib.makeBinPath runtimeTools} \
            --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [libva (lib.getLib pipewire)]} \
            --suffix LD_LIBRARY_PATH : /run/opengl-driver/lib \
            --run 'if [ -z "''${EGL_PLATFORM:-}" ] && [ -n "''${WAYLAND_DISPLAY:-}" ]; then export EGL_PLATFORM=wayland; fi' \
            --run 'if [ -z "''${VK_DRIVER_FILES:-}''${VK_ICD_FILENAMES:-}" ] && [ -d /run/opengl-driver/share/vulkan/icd.d ]; then icds=$(ls /run/opengl-driver/share/vulkan/icd.d/*.json 2>/dev/null | tr "\n" ":"); [ -n "$icds" ] && export VK_DRIVER_FILES="''${icds%:}"; fi' \
            ${lib.optionalString (qqPackage != null) ''
        --set QQ_WAYLAND_FIX_QQ ${lib.getExe' qqPackage "qq"} \
        --set QQ_WAYLAND_FIX_QQ_ROOT "${qqPackage}/opt/QQ"
      ''}
    '';

    passthru.updateScript = nix-update-script {};

    meta = {
      description = "Fix Linux QQ screen sharing, clipboard and screenshot crashes on Wayland";
      longDescription = ''
        通过 LD_PRELOAD 向 Linux QQ 注入四个小库, 不修改 QQ 自身的文件:
        libqq-wl-portal.so (屏幕共享与共享设备音频, 走 PipeWire + xdg-desktop-portal)、
        libqq-clipbridge.so (X11 与 Wayland 剪贴板双向桥)、
        libqq-screenshot.so (截图防闪退)、
        libqq-borderfix.so (共享边框与「提示」通知条隐藏)。

        从应用菜单的「QQ（Wayland修复版）」启动, 或用 `linuxqq-wayland-fix --doctor` 自检。
        上游: https://github.com/SHORiN-KiWATA/linuxqq-wayland-fix (MIT)
      '';
      homepage = "https://github.com/SHORiN-KiWATA/linuxqq-wayland-fix";
      license = lib.licenses.mit;
      platforms = lib.platforms.linux;
      mainProgram = "linuxqq-wayland-fix";
    };
  })
