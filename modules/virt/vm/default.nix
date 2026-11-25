# lossilk.virt._.vm 是绑定主机的 QEMU 虚拟机 guest 子切面。
#
# 本模块提供可跨多个虚拟机宿主复用的通用 QEMU guest 配置，
# 并在 vmVariant 中调整资源、配置端口转发以及启用 sshd。
# vmVariant 内的选项仅在 `nixos-rebuild build-vm` 的输出中生效，不影响实体机配置。
#
# 无头模式或带 GPU 透传等变体在 modules/virt/vm/<variant>.nix 中各自编写独立的 nixos 块。
# 变体不直接引入父切面，因为 qemu.options 类型为 listOf str，NixOS 模块系统对列表采用拼接而非替换。
# 若子切面使用 mkForce，会清除 nixpkgs 模块自动添加的 -kernel、-initrd 和 -append 参数，
# 导致 QEMU 找不到可启动设备。
# 独立编写 nixos 块只需重复 8 行 qemuGuest 以及占位文件系统和 GRUB 配置，维护成本低，因此不抽取公共基类。
{
  lossilk.virt._.vm.nixos = {
    services.qemuGuest.enable = true;

    # 占位文件系统和引导程序配置。VM 宿主由 vmVariant 自动覆盖，这些声明仅用于让 nix flake check 中的 system.build.toplevel 评估通过。
    fileSystems."/" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "ext4";
    };
    boot.loader.grub = {
      enable = true;
      devices = ["nodev"];
    };

    virtualisation.vmVariant = {
      virtualisation = {
        memorySize = 4096;
        cores = 4;
        graphics = true;
        qemu.options = [
          # virtio-vga-gl 配合 virgl 为 guest 提供 EGL_EXT_device_drm，这是启动 Wayland compositor 的前提。
          "-device virtio-vga-gl"
          # gtk 后端开启 gl=on，配合 virtio-vga-gl 通过 virglrenderer 使用宿主机 GPU 加速 guest OpenGL。
          # grab-on-hover=on 让鼠标进入 VM 窗口时自动捕获键盘，按 Ctrl+Alt+G 释放。这样 Super 键会直接发给 VM 内的 Umbriel，不会被宿主桌面管理器拦截。
          # Nix store 中的 qemu 在非 NixOS 宿主上找不到 /run/opengl-driver 会导致 GL 初始化失败，当前宿主机运行 NixOS，直接通过 just build-vm 和 just run-vm 启动即可。
          "-display gtk,gl=on,show-cursor=on,grab-on-hover=on"
          "-device virtio-rng-pci"
          # 将串口与 monitor 多路复用到启动终端的 stdio。NixOS vmVariant 默认内核参数已包含 console=ttyS0,115200n8 和 console=tty0，黑屏时仍可在启动终端查看内核与用户态日志。
          "-serial mon:stdio"
        ];
        forwardPorts = [
          {
            from = "host";
            host.port = 2222;
            guest.port = 22;
          }
        ];
      };

      # 在 VM 内启用 sshd，便于从宿主机连接调试。
      services.openssh = {
        enable = true;
        settings = {
          PermitRootLogin = "no";
          PasswordAuthentication = true;
        };
      };
    };
  };
}
