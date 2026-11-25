{
  lossilk.system._.filesystems.nixos = {pkgs, ...}: {
    environment.systemPackages = [
      pkgs.bindfs
    ];
  };

  # 启用 NTFS 文件系统以按需挂载 Windows 数据盘或移动硬盘，具体挂载策略仍由 host 配置或 udisks2 负责。
  lossilk.system._.filesystems._.ntfs.nixos.boot.supportedFilesystems = ["ntfs"];
}
