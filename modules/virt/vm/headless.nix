# lossilk.virt._.vm._.headless 提供无头 QEMU 虚拟机变体，仅启用命令行与串口，不配置 GPU 透传。
#
# 此切面不继承 virt._.vm。virt._.vm 的 qemu.options 包含 -device virtio-vga-gl 和 -display gtk。
# 模块列表合并会拼接选项而不是替换。若在子切面使用 mkForce，会丢失 nixpkgs 模块自动添加的
# -kernel、-initrd 和 -append，导致 QEMU 找不到启动设备。
# 因此这里定义独立的 nixos 块，包含 qemuGuest、占位文件系统和 GRUB 配置，以及无头专用的 vmVariant。
# vmVariant 关闭图形输出、降低内存与核心配额，并将端口转发设为 2223。
# 跨变体共享的 qemuGuest、文件系统和 GRUB 配置共 8 行，不单独抽取公共模块。
_: {
  lossilk.virt._.vm._.headless.nixos = _: {
    # 无头虚拟机没有显示器，默认不会启用 ttyS0，需要显式向内核传递串口控制台参数。
    # 配合 vmVariant 的 -nographic 选项，QEMU 会将串口重定向到标准输入输出，便于在启动终端中直接交互。
    boot.kernelParams = ["console=ttyS0,115200n8"];

    services.qemuGuest.enable = true;

    # 以下为占位文件系统与引导器配置。
    # VM 主机在构建时由 vmVariant 自动覆盖这些选项。
    # 保留占位值是为了让 system.build.toplevel 通过评估，因为 nix flake check 会同时检查 system.build.toplevel 和 build.vm。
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
        # 无头客机不运行合成器和浏览器，不需要分配高额内存和 CPU 核心。
        memorySize = 2048;
        cores = 2;
        # 设置 graphics = false 会让 nixpkgs 的 qemu-vm.nix 在 !cfg.graphics 为真时自动添加 -nographic。
        # 这里不手动传入 -nographic，避免选项重复触发 QEMU 的 "duplicate -nographic" 警告。
        graphics = false;
        # qemu.options 仅填写 nixpkgs 默认未包含的额外选项。
        # nixpkgs 模块会按平台、graphics 与 directBoot 条件自动添加 -nographic、-usb、
        # -device virtio-keyboard、-kernel、-initrd 和 -append，这里不重复配置。
        qemu.options = [];
        # 宿主机转发端口设为 2223，与 GUI VM 使用的 2222 区分开，使两个虚拟机可以在同一宿主机上同时运行。
        forwardPorts = [
          {
            from = "host";
            host.port = 2223;
            guest.port = 22;
          }
        ];
      };
    };
  };
}
