# 磁盘布局采用 disko luks-btrfs 模板，仅管理根磁盘 nvme0n1。
# 本文件为纯数据模块，只声明 disko.devices，该选项由 default.nix 引入的 disko.nixosModules.disko 提供。
# 文件名前缀 `_` 让 import-tree 按忽略规则跳过它，防止被误解析为 flake-parts 模块。
# 本文件只能由 default.nix 的 `nixos.imports = [ ./_disko.nix ]` 引入，且必须先执行一次 jj 命令快照工作副本，使其导出到 .git 才能进入 Nix store。
# Windows NTFS 数据盘 nvme1n1 不在此声明，该盘仅通过 udisks2 按需挂载，不进行分区或格式化。
{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/disk/by-id/nvme-YMTC_PC411-1TB-B_YMA51T0KA24026073F"; # facter 探测得到的序列号
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          type = "EF00";
          size = "2G";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            # FAT 文件系统没有 Unix 权限位，未指定 umask 时会以 0755 挂载，导致 systemd 写入 random-seed 时发出全局可访问安全警告。
            # umask=0077 同时作用于装机阶段的 disko 与装机后的 fstab。
            mountOptions = ["umask=0077"];
          };
        };
        luks = {
          size = "100%";
          content = {
            type = "luks";
            name = "root";
            settings = {
              allowDiscards = true;
              # 配置 initrd 中的 systemd-cryptsetup 尝试读取 LUKS2 头部的 TPM2 token 实现免密解锁。
              # 只有 crypttab 中声明了 tpm2-device= 选项，systemd 才会尝试 TPM2 解锁，失败后再回退到密码输入提示。
              # 该项写在此处而非 default.nix 的 boot.initrd.luks.devices."root"，因为名称与下方 name 字段绑定，disko 会把 settings 原样并入 boot.initrd.luks.devices.<name>，集中维护可避免两边不一致。
              # 绑定 token 是每台机器只需执行一次的手动步骤，具体命令见 default.nix 中的 boot.initrd.systemd 注释。
              crypttabExtraOpts = ["tpm2-device=auto"];
            };
            content = {
              type = "btrfs";
              subvolumes = {
                "@" = {
                  mountpoint = "/";
                  mountOptions = ["compress=zstd" "noatime"];
                };
                "@home" = {
                  mountpoint = "/home";
                  mountOptions = ["compress=zstd"];
                };
                "@nix" = {
                  mountpoint = "/nix";
                  mountOptions = ["compress=zstd" "noatime"];
                };
                "@log" = {
                  mountpoint = "/var/log";
                  mountOptions = ["compress=zstd"];
                };
              };
            };
          };
        };
      };
    };
  };
}
