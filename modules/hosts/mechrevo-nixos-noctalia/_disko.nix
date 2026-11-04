# 磁盘布局 — Btrfs-on-LUKS (= disko luks-btrfs 模板), 仅 root 盘 nvme0n1.
# 纯数据 module: 只设 disko.devices (该选项由 default.nix import 的 disko.nixosModules.disko 提供).
# 前缀 `_`: import-tree 按 /_ 规则忽略, 不被当 flake-parts 模块误解析; 只经 default.nix 的
#   `nixos.imports = [ ./_disko.nix ]` 引入 (须 git add, Nix 解析路径需它在 store 里).
# Windows NTFS 盘 (nvme1n1) 绝不在此 —— 它只用 udisks2 挂, 不分区/格式化.
{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/disk/by-id/nvme-YMTC_PC411-1TB-B_YMA51T0KA24026073F"; # facter 实测 serial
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
            # FAT 无 Unix 权限位: 不给 umask 时按默认 0755 挂载 → systemd 报
            # "Mount point '/boot' ... is world accessible, which is a security hole!"
            # (random-seed 写入警示). 0077 同时作用于 live disko 与装机后的 fstab.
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
              # 开机免输磁盘密码: 让 initrd 里的 systemd-cryptsetup 去试 LUKS2 header 里
              # 的 TPM2 token。这个开关是**必需**的 —— 光有 token 不会自动生效, systemd
              # 只有在 crypttab 写了 tpm2-device= 时才去解它; 解不开才退回到密码提示。
              #
              # 写在这个文件而不是 default.nix 的 boot.initrd.luks.devices."root": 键名得
              # 跟着下面这个 name 走, 而名字只在这里; disko 把 settings 原样并进
              # boot.initrd.luks.devices.<name>, 两者是同一份配置, 分开放才会漂。
              # 封印 token 是每台机器一次的手工步骤, 见 default.nix 的 boot.initrd.systemd。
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
