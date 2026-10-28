# Pulse —— 系统活动监视器 (进程 / CPU 各核 / 内存 / GPU / 磁盘 / 网络 / 能耗 /
# 温度), 另有托盘读数。上游用 MyGo 框架 (Go + WebKitGTK 前端) 写。
#
# 上游源码私有, 只在 egoist/pulse-feedback 的 release 里发二进制
# (.dmg / .exe / .deb / .tar.gz), 没有可重建的源码入口 —— 所以是重打包
# (同 pkgs/by-name/piliplus), 不是 magpie 那样的源码构建。
# 取 .tar.gz 而不是 .deb: 前者就是 "安装后的应用" 形态 (pulse + pulse.desktop
# + pulse.png), 单个 fetchurl, 不需要 dpkg, 桌面文件里也是裸 `Exec=pulse`,
# 而不是 deb 那份需要改写的绝对路径 `Exec=/opt/pulse/pulse`。
#
# 自更新: 不需要 magpie 那样的 store 护栏补丁。MyGo 的更新器判断 "能不能自更新"
# 靠的是 "能不能在可执行文件所在目录建临时文件" (mygo/updater.go:
# os.MkdirTemp(filepath.Dir(target), ".mygo-update-")), 且整个框架没有任何提权
# 回退 —— 二进制里搜不到 pkexec / sudo。store 路径对用户只读, 这个探针必然失败,
# Enabled() 于是返回 false: 自动检查根本不启动, "Check for Updates" 只显示一句
# 不可用 (plugins/updater 的两处 !enabled() 分支)。这正是 MyGo 文档说的
# "package manager 装的由包管理器更新"。护栏是 "由包管理器安装" 这个事实本身给的,
# 不需要也无法再加: 源码私有 + 二进制 stripped, patch 不进去; 也没有
# MAGPIE_UPDATE_FEED 那样的 feed 环境变量可覆盖。
# 残留的一条: 以 root 跑时 store 路径可写, 探针会通过。桌面应用不该以 root 跑,
# 不作为打包问题处理。
#
# 依赖: 二进制 NEEDED 只有 libc/libdl/libpthread, 整个 GTK/WebKitGTK 栈是运行时
# 用裸 soname dlopen 的 (mygo/internal/linux/ffi.go 等:
# purego.Dlopen("libgtk-3.so.0", ...)), 所以下面这 12 个包必须显式列全 —— 漏一个,
# 应用启动时就是 "cannot load libX"。libc 那几个不用管: nixpkgs 的 ld.so 自带一条
# system search path, 头一项就是它自己所在的 lib 目录 (LD_DEBUG=libs 实测), 补不补
# 都一样。
#
# 它们进的是 LD_LIBRARY_PATH (postFixup 的 wrapper), 不是 RPATH —— RPATH 在这个
# 二进制上写不进去。只要给它设 rpath (实测 20 个字符都算), patchelf 就会把 DYNAMIC
# 连同 .dynstr 整体搬到首页的空白处 (phdr 表之后), 而那一页属于第一个 PT_LOAD,
# 映射属性是 R E: patchelf 只把 DYNAMIC 这一个 phdr 标成 RW, 权限却由外层 PT_LOAD
# 决定, 那页仍然是只读的。而 ld.so 启动时 dl_main 一定要往主可执行文件的动态段写
# DT_DEBUG (调试器 rendezvous) —— 崩溃地址 0x4002e0 正好是那个条目的 d_ptr 字段 ——
# 写只读页, SIGSEGV (SEGV_ACCERR), 连 main 都到不了, 一个字节输出都没有。
#
# 为什么偏偏是它: 上游 Go 工具链出的非 PIE ET_EXEC, .dynstr 只有 316 字节且没有
# 余量 —— 添一个 rpath 既要新动态条目又要新字符串, 而三个 LOAD 首尾相接铺满, 段外
# 没有可写空闲, patchelf 只剩首页这一个去处。所以这不是 patchelf 版本问题: 0.15.2
# 与 0.18 (patchelfUnstable) 的落点分别是 0x400238 / 0x400770, 都在这页里,
# --no-sort 与 --page-size 也改不了落点, 四条全复现同一个段错误。
# 两条反证, 都拿同一份被写坏的二进制做: 把 DT_DEBUG 那个条目的 tag 改成 glibc 不认
# 的值 —— 能跑; 只把第一个 PT_LOAD 的 p_flags 从 R E 改成 RWE —— 也能跑。
#
# 只改解释器则安全 (patchelf 把 INTERP 放进首页已有的空隙, 不动动态段), 而且这正是
# nixpkgs 自己那版 auto-patchelf 的第一步 (构建日志: "setting interpreter of ..."),
# 坏在它随后的第二步 "setting RPATH to: ..."。nixpkgs 里同形的做法叫
# dontAutoPatchelf (十几个包在用, 例如 pkgs/by-name/pa/parsec-bin: 关掉自动 pass,
# 库走 wrapper 的 LD_LIBRARY_PATH)。这里连那个开关也不必 —— 它只是关掉整个 pass,
# 而我们要的那一步自己调一次 patchelf 更直接。
# 下面按 soname 逐个对到 nixpkgs 包:
#   libgtk-3.so.0 / libgdk-3.so.0          -> gtk3
#   libglib / libgobject / libgio-2.0.so.0 -> glib (同一个 lib 目录)
#   libcairo.so.2                          -> cairo
#   libgdk_pixbuf-2.0.so.0                 -> gdk-pixbuf
#   libpango-1.0.so.0                      -> pango
#   libatk-1.0.so.0                        -> at-spi2-core (nixpkgs 里 atk 已并入)
#   libepoxy.so.0                          -> libepoxy
#   libX11.so.6                            -> libx11
#   libXtst.so.6                           -> libxtst (test hooks)
#   libwebkit2gtk-4.1.so.0 / libjavascriptcoregtk-4.1.so.0 -> webkitgtk_4_1
#   libsoup-3.0.so.0                       -> libsoup_3
#   libayatana-appindicator3.so.1          -> libayatana-appindicator (托盘, 可选:
#                                            这一项缺失只让 NewTray 报错, 不拦启动)
#
# 不在上面那张表里的还有一条: GPU 面板。pulse 读 NVIDIA 卡只有 NVML 一条路 ——
# 二进制里是 pulse/internal/metrics.loadNVML / nvmlGPUs 加一整套 nvml* 符号
# (nvmlInit_v2 / nvmlDeviceGetCount_v2 / GetName / GetMemoryInfo / GetTemperature /
# GetUtilizationRates / GetEncoder|DecoderUtilization), 配一个裸 soname
# "libnvidia-ml.so.1"; 全二进制搜不到 "nvidia-smi", 它不 shell out。AMD 那条
# (metrics.amdGPUs) 读的是 /sys/class/drm/card[0-9] 下的 gpu_busy_percent /
# mem_info_vram_*, 对 nvidia-drm 不适用。
#
# 同一个 soname 问题在这里比 GTK 那批更硬: 本机没有 /etc/ld.so.cache
# (ldconfig -p 找不到缓存文件, /etc/ld.so.conf 与 /etc/ld.so.conf.d 都不存在),
# 会话里也没有 LD_LIBRARY_PATH, 而 libnvidia-ml.so.1 全机只存在于
# /run/opengl-driver/lib —— 即硬件驱动库在 NixOS 上的约定位置 (hardware.graphics
# 决定, 见 postFixup 的 driverLink)。所以不带这条路径时 dlopen 直接
# "cannot open shared object file", GPU 一栏空着。实测 (ctypes 复现 pulse 的调用):
# 裸 soname 失败; 加上该路径后 nvmlInit_v2 返回 0, 报出 RTX 4060 与利用率。
{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  patchelf,
  nix-update-script,
  addDriverRunpath,
  at-spi2-core,
  cairo,
  gdk-pixbuf,
  glib,
  gtk3,
  libayatana-appindicator,
  libepoxy,
  libsoup_3,
  libx11,
  libxtst,
  pango,
  webkitgtk_4_1,
}: let
  # 上游用裸 soname dlopen 的库, 见文件头: 这份列表加上 postFixup 里的 driverLink
  # 就是 LD_LIBRARY_PATH 的全部内容 (buildInputs 还兼一个作用 —— 构建沙箱里得有这些
  # 库, installCheck 才跑得起来)。
  #
  # 过一遍 getLib 不是多余的: makeLibraryPath 把每一项拼成 `$pkg/lib`, 而 `$pkg`
  # 取的是 *默认输出*。glib 与 pango 的 outputs 首项是 "bin", 默认输出就是
  # glib-bin / pango-bin, 那里不装 .so —— 实测构建日志里出现过
  # `...-glib-2.88.3-bin/lib` 这种死路径。getLib = getOutput "lib" =
  # pkg.lib or pkg.out or pkg, 拿到的才是装 .so 的那份。
  runtimeLibs = map lib.getLib [
    at-spi2-core
    cairo
    gdk-pixbuf
    glib
    gtk3
    libayatana-appindicator
    libepoxy
    libsoup_3
    libx11
    libxtst
    pango
    webkitgtk_4_1
  ];
in
  stdenv.mkDerivation (finalAttrs: {
    pname = "pulse";
    version = "0.1.29";

    src = fetchurl {
      # asset 名和 tag 都带版本, 没有 piliplus 那种 "文件名里的构建号与 tag 对不上"
      # 的问题。URL 形状 .../releases/download/v<ver>/pulse-<ver>-linux-amd64.tar.gz
      # 正是 nix-update 认得的 GitHub release, 所以 updateScript 能推版本。
      url = "https://github.com/egoist/pulse-feedback/releases/download/v${finalAttrs.version}/pulse-${finalAttrs.version}-linux-amd64.tar.gz";
      hash = "sha256-olXmMKeRMUP7MYTJXER0YF4jj3NAvla33ZA4kcFzcE0=";
    };

    nativeBuildInputs = [
      makeWrapper
      patchelf
    ];

    buildInputs = runtimeLibs;

    # 归档把文件平铺在顶层 (pulse / pulse.desktop / pulse.png / icon.png /
    # entitlements.plist), 没有单一顶层目录; 不指定的话 stdenv 的 sourceRoot
    # 自动探测会因为在顶层数出多个条目而报 "unpacker produced multiple directories"。
    sourceRoot = ".";

    installPhase = ''
      runHook preInstall

      install -Dm755 pulse $out/bin/pulse
      # entitlements.plist 是 macOS 的 code-sign 清单, Linux 用不上, 不装。
      #
      # 图标只有一张 1024x1024 的 pulse.png (tar 里那个 icon.png 是同一张的另一个
      # 名字, 没有别的档), 桌面文件里 `Icon=pulse` 靠 hicolor 主题按名找到它。
      # 但不能装到 1024x1024/apps: 查找是按主题 index.theme 的 `Directories=` 表
      # 逐目录找 <名字>.png 的, 表里没声明的档名等于不存在 —— hicolor 0.18 那张表
      # 到 512x512@2/apps 为止, 只装 1024 那一档时, launcher (Noctalia v5.2.1 的
      # icon_resolver 就是这样) 里名字对得上、文件找不到, 图标一片空白。
      #
      # 两处都放: 512x512@2/apps 是表里 Size=512 / Scale=2 的规范位置, 1024 像素的
      # 资产正落这儿; 512x512/apps 那份留给只认普通档的消费者。档名是标称尺寸,
      # 渲染时按请求尺寸缩放, 所以这张 1024 的文件放在普通档只是名不符实, 视觉无差。
      install -Dm444 pulse.desktop $out/share/applications/pulse.desktop
      install -Dm444 pulse.png $out/share/icons/hicolor/512x512@2/apps/pulse.png
      install -Dm444 pulse.png $out/share/icons/hicolor/512x512/apps/pulse.png

      # 上游桌面文件就是 `Exec=pulse` / `Icon=pulse`, 正好对上 $out/bin/pulse 和
      # 上面的图标名, 整份照搬。断言这两行是为了上游哪天改成绝对路径时在构建期
      # 就报错, 而不是静默装出一份点了没反应的条目。
      desktopFile=$out/share/applications/pulse.desktop
      grep -qx 'Exec=pulse' "$desktopFile"
      grep -qx 'Icon=pulse' "$desktopFile"

      runHook postInstall
    '';

    # GTK3 的对话框要读 org.gtk.Settings.*, 这些 schema 在 gtk3 包里, 而 NixOS 只把
    # 系统 profile 的 schema 放进 XDG_DATA_DIRS —— store 包不自带就一个也查不到。
    # 查不到时 GLib 不是回退默认值, 而是 g_error 直接终止进程: 打开一个 GTK 对话框
    # 应用当场闪退 (magpie 那份本地包实测过同一条:
    # "No GSettings schemas are installed on the system" -> SIGABRT)。
    #
    # 这条的依据是框架级而非观测到的 Pulse 故障: Pulse 与 magpie 同一个 MyGo 框架、
    # 同一套 GTK3 对话框代码 (二进制里有 gtk_file_chooser_* / gtk_about_dialog_*
    # 符号), 只要真打开任何一个对话框就会踩同一个坑。
    # --prefix 而非 --set: 会话自己的 XDG_DATA_DIRS (system profile、用户 profile、
    # flatpak exports) 和 LD_LIBRARY_PATH 都得留着; 查找合并所有目录, 顺序不决定
    # 谁胜出。
    postFixup = ''
      # schema 目录按 <pkg>/share/gsettings-schemas/<name> 摆 (glib setup hook 的
      # 布局)。在这里断言而不是相信这个路径: 布局一变包装就指向空目录, 这条修复
      # 会静默失效。
      test -d ${gtk3}/share/gsettings-schemas/${gtk3.name}/glib-2.0/schemas

      wrapProgram $out/bin/pulse \
        --prefix XDG_DATA_DIRS : ${gtk3}/share/gsettings-schemas/${gtk3.name} \
        --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs} \
        --prefix LD_LIBRARY_PATH : ${addDriverRunpath.driverLink}/lib

      # 上面第二条 --prefix 是 GPU 面板用的: NVML (libnvidia-ml.so.1) 只在硬件驱动库
      # 目录里, 而它不是任何包的 store 路径 —— 是 /run/opengl-driver (driverLink, 由
      # hardware.graphics 决定的符号链接农场), 所以拼不进 makeLibraryPath 那份列表,
      # 只能单独给一条。理由与实测见文件头。
      # 没有 NVIDIA 的机器 (VM host) 上这个目录不存在, LD_LIBRARY_PATH 里多一个死路径
      # 不影响查找 —— 所以无条件加, 不从 host 事实门控。
      #
      # 注释写在调用之后而不是两条 --prefix 之间: 续行反斜杠会把整个调用拼成一行, 中间
      # 那个 `#` 会连它后面的参数一起注释掉, 那正是这条修复要加的参数。

      # 只补解释器, 理由见文件头。必须排在 wrapProgram 之后: 它把真二进制挪到
      # .pulse-wrapped, 这时 $out/bin/pulse 已经是个脚本, patchelf 碰不了。
      patchelf --set-interpreter ${stdenv.cc.bintools.dynamicLinker} $out/bin/.pulse-wrapped
    '';

    # 这个包翻过车: patchelf 写坏的二进制在构建期一路绿到底, 只有运行时才在 ld.so
    # 里 SIGSEGV —— 构建成功不等于产物起得来。无显示时应用自己打印
    # "mygo: cannot open display" 后退出, 被 loader 杀掉则是 128+11, 挂住则是 124。
    # 所以只断言 "它自己退出了", 不锚定上游的文案 (那会随版本漂)。
    doInstallCheck = true;
    installCheckPhase = ''
      # 解释器路径是上面手写进去的, 先确认它真落在磁盘上: 没有动态链接器的平台
      # (静态 stdenv) 上 dynamicLinker 是一个不存在的占位路径, 那次 patchelf 就
      # 成了空转, 而构建照样成功。
      test -x "$(patchelf --print-interpreter $out/bin/.pulse-wrapped)"

      rc=0
      out=$(timeout 60 $out/bin/pulse 2>&1) || rc=$?
      # 吐进构建日志: 失败时能直接看到应用自己说了什么, 而不是只有一个码。
      echo "installCheck: pulse rc=$rc" >&2
      # 写成 || 而不是 &&: phase 跑在 set -e 下, 应用哪天不说话时
      # `[ -n "$out" ] && echo` 会返回 1, 把构建误判成失败。
      [ -n "$out" ] || out="(无输出)"
      echo "$out" >&2
      if [ "$rc" -ge 124 ]; then
        echo "installCheck: pulse 没能自己退出 (rc=$rc) —— ELF/loader 那一层坏了" >&2
        exit 1
      fi
    '';

    passthru.updateScript = nix-update-script {};

    meta = {
      description = "Activity monitor for processes, CPU, memory, GPU, disk, network and power";
      longDescription = ''
        Pulse 在一个窗口里显示进程、CPU 各核、内存、GPU、磁盘、网络、能耗和温度,
        另有托盘读数。上游只发预编译产物 (源码未公开), 本包重打包其 Linux .tar.gz
        并补上 NixOS 缺的运行时环境; 自更新由包管理器接管, 理由见文件开头。
      '';
      homepage = "https://pulse.egoist.dev";
      downloadPage = "https://github.com/egoist/pulse-feedback/releases";
      changelog = "https://github.com/egoist/pulse-feedback/releases/tag/v${finalAttrs.version}";
      # 免费但闭源: 上游没有公开源码, release 里也没有附许可文件, 按惯例标 unfree。
      license = lib.licenses.unfree;
      # 上游只发预编译产物, 没有可从源码重建的构建入口, 同 piliplus 的标注。
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      maintainers = [];
      # 产物只有 linux-amd64 (arm64 那份本 flake 的 systems 也到不了)。
      platforms = ["x86_64-linux"];
      mainProgram = "pulse";
    };
  })
