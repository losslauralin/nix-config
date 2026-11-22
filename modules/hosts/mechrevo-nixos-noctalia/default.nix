# Host: mechrevo-nixos-noctalia —— 真机 (MECHREVO 耀世 16 Pro GM6IX0B),
# "The Noctalia Family" 桌面: Umbriel compositor + Noctalia shell + Noctalia Greeter。
# 由原 niri + DankMaterialShell 方案就地改造; 硬件/磁盘事实保持不变:
#   - ./_disko.nix          声明式分区 (Btrfs-on-LUKS)
#   - ./facter.json         硬件探测报告 (真机 sudo nixos-facter 生成)
#   - nixos-hardware.*       机型通用调优
# Windows NTFS 数据盘 (nvme1n1) 只用 udisks2 按需挂, 不进 disko.
{
  inputs,
  lossilk,
  ...
}: {
  # 本机的三个 input: 分区 (./_disko.nix 那份配置由 disko 求值)、硬件探测输出
  # (./facter.json 的 schema 来自 nixos-facter-modules)、机型通用调优。
  # mechrevo-installer.nix 只在注释里指过来, 不消费 disko。
  flake-file.inputs.disko = {
    url = "github:nix-community/disko";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  flake-file.inputs.nixos-facter-modules.url = "github:numtide/nixos-facter-modules";
  flake-file.inputs.nixos-hardware = {
    url = "github:NixOS/nixos-hardware/master";
    # 它自己的 flake 钉的是 channels.nixos.org 的 nixexprs.tar.xz, 不 follow
    # 就会在 lock 里多出一整份独立 nixpkgs。它的 modules 不依赖 nixpkgs,
    # 只有自己的 tests/formatter 用, 所以跟着根走。
    inputs.nixpkgs.follows = "nixpkgs";
  };

  # den.schema.host.displays 是 host entity 的 schema option: 必须声明在 entity 上
  # (`den.hosts...`), 写在生成切面 (`den.aspects...`) 上会被静默忽略, 消费方
  # (compositor outputs / gaming Display）会拿到空值。
  den.hosts.x86_64-linux.mechrevo-nixos-noctalia = {
    users.loss = {};
    # 本机唯一 GPU 是 NVIDIA (RTX 4060, 无 iGPU), 所以 VA-API 只有
    # nvidia-vaapi-driver 一条路可走。消费方见 lossilk.desktop._.browsers._.chrome:
    # Chromium 对 nvidia-drm 设备默认跳过 VA-API, 得靠这个事实给 chrome 补开关。
    gpu.vaapi = "nvidia";
    displays.eDP-1 = {
      primary = true;
      refresh = 240.0;
      width = 2560;
      height = 1600;
      scaling = 1.35;
    };
  };

  den.aspects.mechrevo-nixos-noctalia = {
    users.loss = {};
    includes = with lossilk; [
      system
      nix
      networking
      # ── 混合切面的机器半边 ──────────────────────────────────────────────
      # 下面四个同时写 nixos.* 与 homeManager/user 类, 所以按 den #694 的终态 include
      # 在宿主上: 用户作用域写的 host 类内容靠 transition default 才回流, 那条默认
      # 2027-01-01 到期, 到期后内容停在 user 作用域 (没有 nixos 类) 等于静默失效。
      #   system/xdg       nixos.xdg.terminal-exec.enable
      #   dev/lang/rust    nixos.nixpkgs.overlays (rust-overlay)
      #   hacking          nixos.programs.wireshark.enable + environment.etc.hosts.mode
      #   virt/arion       nixos.virtualisation.podman.{dockerSocket,dns} + podman 组
      # 它们的 homeManager 半边 (XDG 目录与 sessionVariables、rust 工具链、hacking 包、
      # arion + docker-client) 与 user 半边 (wireshark 组) 由 loss 的
      # den.batteries.host-aspects 投回给用户 ——
      # 这也是本仓库既定的形态: 混合切面挂宿主, 不要两边各 include 一份。
      system._.xdg
      dev._.lang._.rust
      hacking
      virt._.arion # compose 的 Nix 前端, 只作交互式 CLI (原先替 axonhub 起容器)
      desktop._.umbriel-noctalia-desktop
      nix._.nh # 周期性回收: systemd 跑 `nh clean all` (系统 + 所有用户 profile + gcroots)
      ai._.axonhub._.local
      ai._.paseo-daemon # Paseo daemon: host 级常驻服务, 跑在 loss 用户下
      ai._.paseo # Paseo 桌面客户端: GUI 应用, 只上有桌面的机器
      ai._.eta # eta host: 常驻 user service + 本机 PWA 窗口 (本地 by-name 包)
      desktop._.gui
      desktop._.platform._.gstreamer # WebKitGTK 媒体 element: 缺了会让 Tauri 应用白屏/卡加载
      desktop._.apps._.pulse # 系统活动监视器 (MyGo GUI; 本地 by-name 包重打包上游 .tar.gz)
      desktop._.apps._.mygo-music # 本地文件 + 插件曲库的音乐播放器 (MyGo GUI; 同上)
      desktop._.apps._.file-manager # GUI 文件管理器 (Nautilus): 真机有 GUI + udisks2
      desktop._.apps._.obsidian
      desktop._.apps._.prismlauncher # Minecraft Java 版启动器
      desktop._.apps._.hmcl # Minecraft Java 版启动器: LittleSkin 外置登录走这条
      desktop._.apps._.obs-studio # OBS Studio: 游戏录像/回放 + 直播推流
      desktop._.social._.piliplus # B 站第三方客户端 (Flutter; 上游最新版源码构建需更新的 Flutter)
      desktop._.social._.qq
      desktop._.social._.telegram
      desktop._.social._.wechat
      desktop._.localsend
      gaming._.max
      security._.sops
      system._.boot._.plymouth # 图形启动画面 / quiet boot
      system._.filesystems._.ntfs # Windows 数据盘按需挂载支持
      system._.nix-ld # 通用 Linux 二进制 (npm/bun 全局装的 CLI) 的运行垫片
      system._.peripherals._.bluetooth # 真机蓝牙外设支持
      system._.power-mgmt # 笔记本电源模式 / thermal / upower
      networking._.clash-verge # Clash Verge Rev GUI: TUN 走 root 特权服务 (非 setuid)
      networking._.tailscale # tailnet 组网: 远程访问 + exit node
    ];

    nixos = _: {
      imports = [
        ./_disko.nix # 磁盘布局 (本目录单独文件; import-tree 按 /_ 忽略, 只经此 imports 引入)
        inputs.disko.nixosModules.disko
        inputs.nixos-facter-modules.nixosModules.facter
        inputs.nixos-hardware.nixosModules.common-cpu-intel # microcode + kvm-intel + vaapi
        inputs.nixos-hardware.nixosModules.common-gpu-nvidia-nonprime # videoDrivers=["nvidia"]; 单卡无 iGPU 用 nonprime (common-gpu-nvidia=prime 变体要 busId)
        inputs.nixos-hardware.nixosModules.common-pc-laptop # 电源/acpi
        inputs.nixos-hardware.nixosModules.common-pc-laptop-ssd # fstrim
      ];

      # facter 硬件报告: i7-14650HX / Intel Wi-Fi / Motorcomm YT6801 / NVIDIA AD107M 等。
      hardware.facter.reportPath = ./facter.json;

      # 单卡 NVIDIA RTX 4060 (Ada); facter 探测到卡但不启用驱动, 故手写:
      # (闭源放行: den.default 里 nixpkgs.config.allowUnfree = true, 项目级, 不在本文件)
      hardware.graphics.enable = true;
      hardware.nvidia = {
        modesetting.enable = true;
        open = true; # Ada 用 open 内核模块
      };

      # Early KMS: 把 nvidia KMS 栈提前到 initrd 加载。
      # 本机是 Wayland-only (greetd), services.xserver.enable=false, 所以 nixpkgs 里那段
      # `boot.kernelModules = [nvidia nvidia_modeset nvidia_drm]` (被 xserver.enable 门控) 不生效。
      # modeset/fbdev 不在这里重复写: 驱动在 modeset 未被显式禁用时默认就开 fbdev (NVIDIA README
      # 595.112.07 commonproblems 原文), 本机也确实没有任何显式禁用 —— kernelParams 上没有
      # nvidia-drm.*; stage-2 的 /etc/modprobe.d/nixos.conf 里那行
      # `options nvidia-drm fbdev=1 modeset=1` 由 hardware.nvidia.modesetting.enable (default.nix:118)
      # 生成, 实测 fbcon 切到 nvidia-drmdrmfb。再写一遍只是噪音。
      # 也不需要 nvidia_uvm (CUDA 用, 保持 nixpkgs 的 stage-2 softdep 加载)。GSP 固件随 hardware.firmware 进 initrd。
      boot.initrd.kernelModules = ["nvidia" "nvidia_modeset" "nvidia_drm"];

      # 光把 nvidia KMS 提前还不够: simpledrm 是平台驱动, 仍先注册, 于是开机头两秒有两个
      # DRM 设备, 且先出现的那个会在使用者手里被拔掉。实测时序 (journalctl -b -1 -o short-precise):
      #   01:32:44.109 simpledrm 注册在 minor 0 —— /dev/dri/card0, 也就是固件帧缓冲
      #   01:32:44.172 plymouth 启动, 落在窗口内 63 ms
      #   01:32:46.367 nvidia-drm 才注册在 minor 1 —— /dev/dri/card1, 而 card0 此后消失
      #                (现在 /dev/dri 里只剩 card1; 内核没打印 simpledrm 的移除)
      # 窗口内拿到 card0 的程序用的是固件模式与步长, 之后设备被热拔, 画面停在半截/花屏:
      # 这是已知的问题形态, 见 Ubuntu LP #2060268 (2024-04-05, "the phantom monitor is
      # /dev/dri/card0 which is still controlled by simpledrm, while Nvidia uses
      # /dev/dri/card1") 与 LP #2115451 (2025-06-26, 登录界面先在 simpledrm 上起来,
      # 一两秒后显卡被换成真驱动 → 冻结)。greetd 不在此列: 它比 nvidia-drm 晚 5 秒起,
      # 25 次开机的间隔都是 5-11 秒, 从没进过窗口; 卡在窗口里的是 plymouth。
      #
      # 所以挡掉 simpledrm 本身, 让开机全程只有一个 DRM 设备。名字取自现跑内核
      # (6.18.63 的 /proc/kallsyms: __initcall__kmod_simpledrm__1040_946_simpledrm_platform_driver_init6),
      # 它在本机是内建 (CONFIG_DRM_SIMPLEDRM=y, /proc/config.gz)。代价: 固件帧缓冲不再出现,
      # 万一 nvidia 驱动起不来就没有图形控制台可看 —— nvidia KMS 已在 initrd 里, 这个风险与现状同级。
      # 退回一行: 删掉下面这行即可。
      boot.kernelParams = ["initcall_blacklist=simpledrm_platform_driver_init"];

      # TPM2 免密解锁的另一半 (crypttab 那半在 ./_disko.nix)。
      # nixpkgs 只在 boot.initrd.systemd.tpm2.enable 为 true 时把 token 插件
      # libcryptsetup-token-systemd-tpm2.so 放进 initrd (luksroot.nix 的 storePaths);
      # 少了它, crypttab 里的 tpm2-device=auto 无从执行, 开机照样弹密码。
      # systemd 版 stage 1 在这个 nixpkgs 里已是默认 (boot.initrd.systemd.enable = true),
      # 所以这里只差插件和 tpm 驱动 (tpm-tis / tpm-crb 由该选项自己加进 initrd)。
      #
      # 封印 (每台机器一次, 要密码, 不由 rebuild 完成):
      #   sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 /dev/nvme0n1p2
      # 换过封印策略要重做时加 --wipe-slot=tpm2。密码槽不动, 它还是 TPM 失配时的退路:
      # PCR7 随 Secure Boot 开关、固件/dbx 更新 (本机开了 fwupd) 变化, 变了 token 就失效,
      # 开机退回输密码, 重跑上面那条命令即可。
      #
      # 前提把话说清楚: 本机 Secure Boot 现在是关的 (bootctl: "Secure Boot: disabled"),
      # 这时 PCR7 只是「SB 关着」这一个常数, token 对**任何**引导都成立 —— 拿到机器的人
      # 用 U 盘启自己的系统就能让 TPM 交钥匙。即: TPM2 只挡住「把盘拆走换机器读」,
      # 挡不住「就地启别的系统」。要恢复这个防护得补 Secure Boot (lanzaboote + sbctl),
      # 再重封一次 token, PCR7 才会真正随引导链走。
      boot.initrd.systemd.tpm2.enable = true;

      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;
      zramSwap.enable = true;

      # WebKitGTK + NVIDIA 专有驱动在 Wayland 下的既有缺陷 (tauri-apps/tauri#9394,
      # 官方文档 https://v2.tauri.app/develop/debug/linux-graphics/ 收录):
      # WebKitGTK 的 DMA-BUF 渲染器会向 NVIDIA 驱动要它不提供的 buffer 格式,
      # 导致 Tauri 应用启动即崩:
      #   Gdk-Message: Error 71 (协议错误) dispatching to Wayland display.
      #
      # 官方四级缓解措施里, 这是第 2 级 —— 关掉 explicit sync 后 NVIDIA 回退到
      # implicit sync, 官方说法是 "often fixes the Wayland Error 71 crash without
      # a performance cost", 即**保留硬件加速**。本机已实测: 单加这个变量就不再
      # 崩溃 (完整跑完, 后端 200 OK, 前端 JS 执行)。
      #
      # 为什么不一起加第 3 级 WEBKIT_DISABLE_DMABUF_RENDERER=1:
      # 那一级是第 2 级不管用时才用的, 代价是关掉一条更快的渲染路径。本机这个
      # 变量从未被隔离验证过 —— 当时它和别的变量混在一起测, 而真正让 GLib
      # CRITICAL / 白屏消失的是 GStreamer 插件 (见 desktop/platform/gstreamer.nix,
      # 那才是白屏的真因)。所以这里不加, 除非将来实测证明非加不可。
      #
      # 为什么写在这里 (host 而非某个应用的切面): "这台机器有 NVIDIA" 是机器事实,
      # 而变量跟着机器走才成立 —— VM host 没有 GPU, 把变量塞进应用包会让它白白
      # 降级渲染。这里也不写 `if host.gpu == ...`: host spec 只写值。
      #
      # 曾经这里还叠过 WEBKIT_SKIA_ENABLE_CPU_RENDERING=1, 理由是 SkiaGPUWorker
      # 线程在 libnvidia-eglcore 析构期段错误 (WebKitWebProcess SIGSEGV,
      # GrDirectContextD1Ev <- SkiaGLContext strongDeref <- __call_tls_dtors)。
      # 已实测隔离: 那个崩溃的**真正触发条件是关掉上面这个 implicit sync**,
      # 不是缺 CPU 渲染。三层对照 (同一个 WebKitGTK 应用, 打开一次弹窗):
      #   保留 L2 + 保留 CPU_RENDERING -> 正常 (旧配置)
      #   保留 L2 + 去掉 CPU_RENDERING -> 正常  <- 证明 CPU_RENDERING 冗余
      #   去掉 L2 + 去掉 CPU_RENDERING -> SIGSEGV, 栈与上面记录一致
      # 即: 只要 __NV_DISABLE_EXPLICIT_SYNC=1 在, SkiaGPUWorker 就不会踩到那个
      # 析构路径, 无需放弃 GPU 绘制。曾把该崩溃误判为独立缺陷, 是因为当时它和
      # 缺 GSettings schema (缩放错乱, 会放大异常渲染路径) 混在一起观察。
      # 故**不再**设 CPU_RENDERING, 保留硬件加速。
      # 若将来 NVIDIA 修掉 explicit sync 下的这个崩溃, 可再删掉这一行回到完全默认。
      environment.sessionVariables = {
        __NV_DISABLE_EXPLICIT_SYNC = "1";
        # nvidia-vaapi-driver 只提供 nvidia_drv_video.so, 其自述(README)写明 libva
        # 2.20+ 必须点名才会加载它 —— libva 不会按 GPU 厂商自动挑。写在这里而不是
        # chrome 切面: "这台机器是 NVIDIA" 是机器事实, 且 libva 的消费者不止 chrome
        # (mpv 等同样读这个变量), 而 GUI 程序的 env 来自 greetd 会话 (pam_env),
        # 不吃 HM 的 home.sessionVariables。
        LIBVA_DRIVER_NAME = "nvidia";
      };

      # Windows NTFS 数据盘 (nvme1n1p1, label 数据): 绝不分区/格式化 → 不进 disko;
      # 开机 rw 挂到 /mnt/win_d. nofail: 盘不在也不阻塞开机.
      # 注意: Windows 侧保持快速启动/休眠关闭, 否则脏卷会让 ntfs3 降级只读挂载.
      fileSystems."/mnt/win_d" = {
        device = "/dev/disk/by-uuid/CEEB00109B98B771";
        fsType = "ntfs3";
        options = ["rw" "uid=1000" "gid=100" "iocharset=utf8" "nofail" "x-systemd.device-timeout=10"];
      };

      # 其余移动盘/临时盘仍由 udisks2 按需挂 (文件管理器点击 / udisksctl).
      services.udisks2.enable = true;

      services.fwupd.enable = true; # 固件更新 (真机)

      nixpkgs.hostPlatform = "x86_64-linux";
      # Noctalia Greeter 负责 greetd 登录界面与用户会话选择.
    };

    # user class 路由到 users.users.loss.extraGroups
    user.extraGroups = ["video" "input"];
  };
}
