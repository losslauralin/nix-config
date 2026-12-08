# 主机 mechrevo-nixos-noctalia 对应真机 MECHREVO 耀世 16 Pro GM6IX0B。
# 该主机采用 "The Noctalia Family" 桌面，由 Umbriel compositor、Noctalia shell 和 Noctalia Greeter 组成。
# 配置由原 niri 和 DankMaterialShell 方案就地改造，硬件和磁盘事实保持不变，包含以下来源：
#   - ./_disko.nix 声明基于 LUKS 的 Btrfs 分区。
#   - ./facter.json 保存真机运行 sudo nixos-facter 生成的硬件探测报告。
#   - nixos-hardware 模块提供机型通用调优。
# Windows NTFS 数据盘 nvme1n1 仅通过 udisks2 按需挂载，不纳入 disko。
{
  inputs,
  lossilk,
  ...
}: {
  # disko 用于求值 ./_disko.nix 的分区配置。
  # nixos-facter-modules 提供 ./facter.json 的 schema，nixos-hardware 提供机型通用调优。
  # mechrevo-installer.nix 仅在注释中引用此文件，不使用 disko。
  flake-file.inputs.disko = {
    url = "github:nix-community/disko";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  flake-file.inputs.nixos-facter-modules.url = "github:numtide/nixos-facter-modules";
  flake-file.inputs.nixos-hardware = {
    url = "github:NixOS/nixos-hardware/master";
    # 上游 flake 默认锁定 channels.nixos.org 的 nixexprs.tar.xz，不设置 follows 会在 flake.lock 中引入一份独立的 nixpkgs。
    # 上游模块本身不依赖 nixpkgs，只有上游的测试和 formatter 使用它，因此这里跟随根 flake 的 nixpkgs。
    inputs.nixpkgs.follows = "nixpkgs";
  };

  # den.schema.host.displays 是 host entity 的 schema option，必须声明在 den.hosts 实体上。
  # 如果将其写入 den.aspects 生成切面，求值会静默忽略该值，导致 compositor outputs 和 gaming Display 消费方读到空值。
  den.hosts.x86_64-linux.mechrevo-nixos-noctalia = {
    users.loss = {};
    # 本机只有一块 NVIDIA RTX 4060 显卡且无核显，因此 VA-API 只能使用 nvidia-vaapi-driver。
    # Chromium 默认对 nvidia-drm 设备跳过 VA-API，lossilk.desktop._.browsers._.chrome 会读取此事实并为 Chrome 添加启用参数。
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
    includes = with lossilk; [
      system
      nix
      networking
      # 同时包含 nixos 和 homeManager 或 user 类的混合切面按 den #694 约定统一包含在宿主上，由 checks.den-invariants 校验。
      # 这些混合切面各自包含以下 nixos 级配置：
      #   - system/xdg 启用 nixos.xdg.terminal-exec.enable。
      #   - dev/lang/rust 通过 nixos.nixpkgs.overlays 注入 rust-overlay。
      #   - desktop/apps/akproxy 通过 nixos.nixpkgs.overlays 注入上游 akproxy flake 的 overlays.default。
      #   - hacking 启用 nixos.programs.wireshark.enable 并设置 environment.etc.hosts.mode。
      #   - virt/arion 配置 nixos.virtualisation.podman.{dockerSocket,dns} 和 podman 组。
      #   - security/sops 在 nixos 和 homeManager 两侧配置 sops.age.keyFile，见下方 security._.sops。
      #   - security/keyring 在 nixos 侧启用 services.gnome.gnome-keyring，在 homeManager 侧启动 gnome-keyring-daemon 用户服务。
      # 它们的 homeManager 和 user 配置由 loss 的 den.batteries.host-aspects 投影到用户侧，不要在宿主和用户两边重复包含。
      system._.xdg
      dev._.lang._.rust
      hacking
      virt._.arion # 作为 compose 的 Nix 交互式 CLI。
      desktop._.umbriel-noctalia-desktop
      nix._.nh # 通过 systemd 定期执行 nh clean all，清理系统、全部用户 profile 和 gcroots。
      ai._.cc-switch # 在 Claude Code、Codex 等工具间切换 API 供应商，包在 pkgs/by-name/cc-switch。
      ai._.eta # 启用本地 by-name 打包的 eta 常驻用户服务和桌面客户端。
      ai._.paseo-daemon # 常驻 Paseo daemon（若只由桌面客户端临时托管可移除此行）。
      ai._.paseo # 安装本地一体化打包的 Paseo（桌面客户端 + CLI）。
      desktop._.gui
      desktop._.platform._.gstreamer # 提供 WebKitGTK 媒体组件，缺少时会导致 Tauri 应用白屏或卡在加载阶段。
      desktop._.apps._.pulse # 提供本地 by-name 重打包上游 .tar.gz 的 MyGo GUI 系统活动监视器。
      desktop._.apps._.omamail # 提供取代 thunderbird 的 NSH(GTK4) 邮件客户端，包在 pkgs/by-name/omamail。
      desktop._.apps._.mygo-music # 提供支持本地文件和插件曲库的 MyGo GUI 音乐播放器，同样由本地 by-name 包重打包上游 .tar.gz。
      desktop._.apps._.disktree # 提供按嵌套 treemap 展示磁盘占用的 GTK4 磁盘空间浏览器，同样由本地 by-name 包重打包上游 .tar.gz。
      desktop._.apps._.akproxy # 提供订阅转 OpenAI 接口的代理 GUI，包与构建方式由上游 akproxy flake 的 overlay 提供。
      desktop._.apps._.file-manager # 启用 luciole GUI 文件管理器，配合真机桌面环境和 udisks2 使用。
      desktop._.apps._.obsidian
      desktop._.apps._.prismlauncher # 提供 Minecraft Java 版启动器。
      desktop._.apps._.hmcl # 提供支持 LittleSkin 外置登录的 Minecraft Java 版启动器。
      desktop._.apps._.obs-studio # 用于游戏录像、回放和直播推流。
      desktop._.social._.piliplus # 提供 Flutter 编写的 B 站第三方客户端，上游最新版源码构建需要更新的 Flutter 版本。
      desktop._.social._.qq
      desktop._.social._.telegram
      desktop._.social._.wechat
      desktop._.omasend # 提供 LocalSend 协议的 GTK4 客户端 omasend，并由切面开放 53317 的 TCP/UDP 入站端口。
      gaming._.max
      security._.sops
      security._.keyring # 提供 org.freedesktop.secrets（Secret Service），供 Electron safeStorage 等 libsecret 客户端使用。
      system._.boot._.quiet # 启用静默启动且不启用 Plymouth。
      system._.filesystems._.ntfs # 提供 Windows 数据盘按需挂载支持。
      system._.nix-ld # 为 npm 和 bun 全局安装的通用 Linux 二进制 CLI 提供动态链接兼容层。
      system._.peripherals._.bluetooth # 启用真机蓝牙外设支持。
      system._.power-mgmt # 配置笔记本电源模式、温控和 upower。
      networking._.clash-verge # 启用 Clash Verge Rev GUI，其 TUN 模式通过 root 特权服务而非 setuid 运行。
      networking._.tailscale # 接入 tailnet 以支持远程访问和 exit node。
    ];

    nixos = _: {
      imports = [
        ./_disko.nix # 声明磁盘布局，因文件名以 _ 开头而被 import-tree 忽略，只通过此处 imports 引入。
        inputs.disko.nixosModules.disko
        inputs.nixos-facter-modules.nixosModules.facter
        inputs.nixos-hardware.nixosModules.common-cpu-intel # 启用 Intel microcode、kvm-intel 和 VA-API。
        inputs.nixos-hardware.nixosModules.common-gpu-nvidia-nonprime # 设置 videoDrivers 为 nvidia，单卡无核显机型选用 nonprime，避免 prime 变体要求填写 busId。
        inputs.nixos-hardware.nixosModules.common-pc-laptop # 启用笔记本电源和 ACPI 调优。
        inputs.nixos-hardware.nixosModules.common-pc-laptop-ssd # 启用 SSD 定时 fstrim。
      ];

      # 该硬件报告记录了 i7-14650HX、Intel Wi-Fi、Motorcomm YT6801 和 NVIDIA AD107M 等设备。
      hardware.facter.reportPath = ./facter.json;

      # 本机为单卡 NVIDIA RTX 4060 Ada 架构，facter 能探测到显卡但不会自动启用驱动，因此需要显式配置。
      # 闭源软件许可已在项目级的 den.default 中通过 nixpkgs.config.allowUnfree = true 全局启用，不在此文件重复声明。
      hardware.graphics.enable = true;
      hardware.nvidia = {
        modesetting.enable = true;
        open = true; # Ada 架构使用开源内核模块。
      };

      # 将 nvidia KMS 驱动栈提前到 initrd 阶段加载以启用 Early KMS。
      # 本机仅使用 Wayland 和 greetd，且 services.xserver.enable 为 false，因此 nixpkgs 中受 xserver.enable 控制的 boot.kernelModules 不会生效。
      # 此处不重复配置 modeset 和 fbdev 参数。
      # NVIDIA 595.112.07 README 的 commonproblems 章节说明，只要未显式禁用 modeset，驱动就默认开启 fbdev。
      # 本机的 boot.kernelParams 中没有 nvidia-drm.* 参数，stage-2 的 /etc/modprobe.d/nixos.conf 已由上方 hardware.nvidia.modesetting.enable 生成 `options nvidia-drm fbdev=1 modeset=1`。
      # 实测 fbcon 已切换到 nvidia-drmdrmfb。
      # 此处不加入用于 CUDA 的 nvidia_uvm，保持 nixpkgs 在 stage-2 通过 softdep 按需加载。
      # GSP 固件会随 hardware.firmware 一同打包进 initrd。
      boot.initrd.kernelModules = ["nvidia" "nvidia_modeset" "nvidia_drm"];

      # 禁用固件 simpledrm，避免它在 nvidia-drm 初始化时被热拔出导致花屏。
      # 禁用后系统只注册单个 DRM 设备 nvidia-drm，/dev/dri 下只有 card0，fb0 为 nvidia-drmdrmfb。
      # 参考提交 2315a94 以及 Launchpad 缺陷 2060268 和 2115451。
      boot.kernelParams = ["initcall_blacklist=simpledrm_platform_driver_init"];

      # 启用 initrd 中的 TPM2 支持，与 ./_disko.nix 中的 crypttab 配置配合实现免密解锁。
      # nixpkgs 仅在 boot.initrd.systemd.tpm2.enable 为 true 时，通过 luksroot.nix 的 storePaths 将 libcryptsetup-token-systemd-tpm2.so 打包进 initrd。
      # 缺少该插件时，crypttab 中的 tpm2-device=auto 无法生效，开机仍会要求输入密码。
      # 当前 nixpkgs 默认将 boot.initrd.systemd.enable 设为 true，因此此处只需补齐该插件以及由此选项自动加入 initrd 的 tpm-tis 和 tpm-crb 驱动。
      #
      # 每台机器需手动执行一次以下命令将密钥绑定到 TPM2，该步骤需要输入密码，不会随 rebuild 自动执行：
      #   sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 /dev/nvme0n1p2
      # 更改绑定策略并重新写入时追加 --wipe-slot=tpm2，保留原密码槽作为 TPM 校验失败时的备用解锁方式。
      # PCR7 会随 Secure Boot 状态、固件和 dbx 更新而变化，本机已启用 fwupd。
      # 当 PCR7 变化导致 token 失效时，开机将回退到密码输入，登录系统后重新执行上述命令即可。
      #
      # 本机当前关闭了 Secure Boot，bootctl 输出为 "Secure Boot: disabled"。
      # 在此状态下 PCR7 只记录 Secure Boot 关闭这一常量，任意引导环境都能通过校验，物理接触机器的人使用 U 盘启动其他系统即可从 TPM 读取密钥。
      # 因此当前 TPM2 配置只能防止拆下硬盘在其他机器上读取，不能防止在本机启动其他系统。
      # 若要补齐该防护，需先通过 lanzaboote 和 sbctl 启用 Secure Boot，再重新绑定 token，使 PCR7 随引导链度量值变化。
      boot.initrd.systemd.tpm2.enable = true;

      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;
      zramSwap.enable = true;

      # 此变量用于缓解 WebKitGTK 与 NVIDIA 专有驱动在 Wayland 下的缺陷，详见 tauri-apps/tauri#9394 和 https://v2.tauri.app/develop/debug/linux-graphics/。
      # WebKitGTK 的 DMA-BUF 渲染器会向 NVIDIA 驱动请求其不支持的 buffer 格式，导致 Tauri 应用启动即崩溃并输出以下错误：
      #   Gdk-Message: Error 71 (协议错误) dispatching to Wayland display.
      #
      # 在官方四级缓解方案中，此变量属于第 2 级。
      # 关闭 explicit sync 后 NVIDIA 会回退到 implicit sync，官方文档说明该方案 "often fixes the Wayland Error 71 crash without a performance cost"，能够保留硬件加速。
      # 本机实测仅设置该变量即可避免崩溃，后端返回 200 OK 且前端 JS 正常执行。
      #
      # 此处不启用第 3 级 WEBKIT_DISABLE_DMABUF_RENDERER=1，因为该方案会关闭更快的渲染路径，仅在第 2 级无效时才需要使用。
      # 该变量在本机从未经过隔离验证，先前测试中真正消除 GLib CRITICAL 日志和白屏问题的是 desktop/platform/gstreamer.nix 提供的 GStreamer 插件。
      #
      # 该变量声明在主机配置而非单个应用切面中，因为配备 NVIDIA 显卡属于本机硬件事实，写入应用切面会使无 GPU 的虚拟机主机也降级渲染。
      # 主机规格文件只声明具体值，因此此处不编写条件判断。
      #
      # 此前此处还配置过 WEBKIT_SKIA_ENABLE_CPU_RENDERING=1，用于规避 SkiaGPUWorker 线程在 libnvidia-eglcore 析构期间引发的 WebKitWebProcess SIGSEGV。
      # 崩溃调用栈从 __call_tls_dtors 调用 SkiaGLContext strongDeref 再进入 GrDirectContextD1Ev。
      # 隔离测试表明该崩溃的真正触发条件是移除了 __NV_DISABLE_EXPLICIT_SYNC=1，而非缺少 CPU 渲染。
      # 在同一 WebKitGTK 应用中打开一次弹窗的三组对照结果如下：
      #   - 保留第 2 级变量并保留 CPU_RENDERING 时运行正常，对应旧配置。
      #   - 保留第 2 级变量并移除 CPU_RENDERING 时运行正常，证明 CPU_RENDERING 冗余。
      #   - 同时移除第 2 级变量和 CPU_RENDERING 时复现上述调用栈的 SIGSEGV。
      # 只要启用 __NV_DISABLE_EXPLICIT_SYNC=1，SkiaGPUWorker 就不会触发该析构崩溃，无需放弃 GPU 绘制。
      # 先前将该崩溃误判为独立缺陷，是因为测试时混入了缺少 GSettings schema 导致的缩放异常。
      # 因此此处不再设置 WEBKIT_SKIA_ENABLE_CPU_RENDERING，若未来 NVIDIA 修复 explicit sync 下的该崩溃，可移除此行恢复默认设置。
      environment.sessionVariables = {
        __NV_DISABLE_EXPLICIT_SYNC = "1";
        # nvidia-vaapi-driver 仅提供 nvidia_drv_video.so，其 README 说明 libva 2.20 及以上版本不会按 GPU 厂商自动选择驱动，必须显式指定名称才会加载。
        # 此变量声明在主机层而非 Chrome 切面中，因为使用 NVIDIA 显卡属于主机事实，且 mpv 等其他 libva 消费者也会读取该变量。
        # GUI 程序的环境变量来自 greetd 会话的 pam_env，不会读取 Home Manager 的 home.sessionVariables。
        LIBVA_DRIVER_NAME = "nvidia";
      };

      # Windows NTFS 数据盘位于 nvme1n1p1，卷标为 "数据"，不执行分区或格式化，因此不纳入 disko。
      # 该分区开机时以读写模式挂载到 /mnt/win_d，nofail 选项可避免硬盘缺失时阻塞启动。
      # Windows 侧必须关闭快速启动和休眠，否则脏卷会导致 ntfs3 降级为只读挂载。
      fileSystems."/mnt/win_d" = {
        device = "/dev/disk/by-uuid/CEEB00109B98B771";
        fsType = "ntfs3";
        options = ["rw" "uid=1000" "gid=100" "iocharset=utf8" "nofail" "x-systemd.device-timeout=10"];
      };

      # 其余移动盘和临时盘由 udisks2 通过文件管理器或 udisksctl 按需挂载。
      services.udisks2.enable = true;

      services.fwupd.enable = true; # 为真机启用固件更新服务。

      nixpkgs.hostPlatform = "x86_64-linux";
      # Noctalia Greeter 负责 greetd 登录界面与用户会话选择。
    };

    # user 类配置会路由到 users.users.loss.extraGroups。
    user.extraGroups = ["video" "input"];
  };
}
