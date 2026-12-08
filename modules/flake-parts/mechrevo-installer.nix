# 本模块构建 mechrevo-nixos-noctalia 的离线安装 ISO。
#
# 不能直接为主机配置添加 isoImage，因为 disko.enableConfig 默认值为 true。
# disko 注入的 LUKS 配置会让 live 环境的 initrd 查找 disk-main-luks 标签，导致启动进入 emergency mode。
# 本模块生成独立的安装器配置，不注册 den host，不进入 nixosConfigurations，也不影响 deploy 或拓扑。
# 该配置由以下部分组成:
#   * live 环境使用 installation-cd-minimal 和 disko 工具链，并设 disko.enableConfig = false。
#   * isoImage.storeContents 包含目标系统 toplevel，将完整闭包嵌入 ISO，开机时由 register-nix-paths 自动注册。该 toplevel 直接取自主机 nixosConfiguration，与真机完全一致。
#   * 仓库源码经由 system.extraDependencies 写入 live store，install.sh 直接从 store 复制，不依赖 ISO 挂载路径，避免挂载方式不同导致硬编码路径失效。
#
# live 控制台没有 CJK 字体，因此 install.sh、motd 和 /etc/INSTALL.md 等全部 tty 可见输出都使用 ASCII 英文，仅本文件注释使用中文。
#
# 安装流程不采用全自动模式。LUKS 口令是磁盘的安全边界，必须由操作者输入，写入 ISO 或 flake 会随介质泄露。
# 擦除磁盘不可逆，因此默认要求显式确认。
# 实际需要交互的只有两步，一是输入 YES 确认，设置 AUTO_CONFIRM=1 可跳过，二是输入 LUKS 口令。
# disko 会要求输入两遍口令，并在后续格式化和打开卷时复用，不再重复询问。分区布局、闭包校验、源码复制和系统安装全部自动完成。
#
# 使用步骤如下:
#   1. 运行 nix build .#mechrevo-installer-iso 构建镜像。
#   2. 使用 dd 将镜像写入 U 盘并引导，系统会自动以 root 登录并通过 motd 显示操作提示。
#   3. 运行 mechrevo-install 开始安装。
#
# 已知问题:
#   * 如果预检报告 "path ... was modified!"，或者跳过预检时 nixos-install 报告 "hash mismatch importing path ..."，表示构建机 store 中的该路径已损坏，NAR 内容与 SQLite 记录不一致。此时需先在构建机运行 nix store repair <path>，再重新构建 ISO。安装脚本已禁用 substituters，不会联网修复。
#   * 安装后首次执行 nixos-rebuild 需要联网拉取 flake.lock 中声明的 inputs，这些 inputs 不随 ISO 分发。
{
  inputs,
  lib,
  ...
}: let
  hostName = "mechrevo-nixos-noctalia";
  system = "x86_64-linux";
  inherit (inputs) nixpkgs;
  modulesPath = "${nixpkgs}/nixos/modules";

  # 将仓库源码加入 live store，供 install.sh 直接复制到目标系统。
  # 本文件位于 modules/flake-parts/，因此 ../.. 指向仓库根目录。
  # 这里必须使用路径字面量而非 lib.cleanSource，因为 flake 纯求值模式下 cleanSource 会产生非法路径。
  repoSource = ../..;

  # 这是 tty 中唯一供人工阅读的文档，motd 与 install.sh 都引导用户查看它。
  installGuide = ''
    mechrevo-nixos-noctalia offline install guide
    =============================================

    Installs the host "mechrevo-nixos-noctalia" (Btrfs-on-LUKS on /dev/nvme0n1)
    from the closure embedded in this ISO. No network is used or required.

    Quick start
    -----------
      mechrevo-install          # same as: /etc/install.sh

    What the script does
    --------------------
      1/5  verify the embedded store closure (NAR hashes)   [skip: SKIP_VERIFY=1]
      2/5  partition /dev/nvme0n1 with disko (ERASES the disk)
      3/5  copy the repo source to /mnt/etc/nixos
      4/5  nixos-install --closure (substituters disabled: offline, fails fast)
      5/5  set the login password for loss (the config ships none)

    Prompts you will see
    --------------------
      "Continue? type YES"   the disk will be wiped; AUTO_CONFIRM=1 skips it
      "Enter password ..."   LUKS passphrase, typed twice (enter + confirm);
                             disko reuses it to open the volume, so this is the
                             only passphrase entry. It cannot be automated away:
                             the passphrase is the disk security boundary and is
                             never stored on the ISO.
      "New password"         login password for user loss, typed twice. The
                             repository declares no password, so this is the
                             only way to get a usable account after reboot.

    After the install
    -----------------
      reboot and unlock the disk with the passphrase, then:
        nixos-rebuild switch --flake /etc/nixos#mechrevo-nixos-noctalia
      This first rebuild needs network for the flake inputs pinned in flake.lock.

    If step 1/5 fails
    -----------------
      "path ... was modified!" = the store path baked into this ISO is corrupt
      (NAR bytes vs SQLite hash). Nothing has been written to disk yet. Repair
      the workstation store (nix store repair <path>) and rebuild the ISO.
  '';

  motd = ''
    mechrevo-nixos-noctalia offline installer
      install : mechrevo-install     (or /etc/install.sh)
      guide   : install-guide        (or cat /etc/INSTALL.md)
    Target disk /dev/nvme0n1 will be ERASED. The LUKS passphrase is asked
    during the install (twice: enter + confirm).
  '';
in {
  flake = {config, ...}: let
    # 直接引用主机 nixosConfiguration 的系统 toplevel，保证与真机闭包完全一致。
    targetClosure = config.nixosConfigurations.${hostName}.config.system.build.toplevel;
  in {
    packages.${system}.mechrevo-installer-iso = let
      # 独立求值 live 安装环境配置，与目标主机配置隔离。
      live = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix"

          inputs.disko.nixosModules.disko
          # live 仅作为安装环境，不注入任何 fileSystems 或 boot.initrd.luks 配置。
          {disko.enableConfig = lib.mkForce false;}

          # 复用真机磁盘布局，仅读取 disko.devices，不引入主机 nixos 配置。
          (import ../hosts/mechrevo-nixos-noctalia/_disko.nix)

          ({
            pkgs,
            config,
            lib,
            ...
          }: {
            # 将仓库源码纳入 live 闭包以存入 ISO 的 Nix store，不再使用 isoImage.contents。
            system.extraDependencies = [repoSource];

            environment.etc = {
              "INSTALL.md".text = installGuide;
              "install.sh" = {
                mode = "0755";
                text = ''
                  #!/bin/bash
                  set -euo pipefail

                  trap 'echo "[FAIL] install aborted, see the error above" >&2' ERR

                  echo "=========================================================="
                  echo "  mechrevo-nixos-noctalia offline installer"
                  echo "  guide: /etc/INSTALL.md  (install-guide)"
                  echo "  target disk: /dev/nvme0n1  -- all data will be ERASED"
                  echo "=========================================================="

                  if [[ ! -v AUTO_CONFIRM ]]; then
                    read -r -p "Continue? type YES: " answer
                    [[ "$answer" == "YES" ]] || { echo "cancelled."; exit 1; }
                  fi

                  # 预检 ISO 内嵌闭包的 NAR 内容与注册 hash 是否一致，损坏时提前中止，避免 nixos-install 复制中途失败。
                  # 预检需要完整读取闭包，设置 SKIP_VERIFY=1 可跳过。
                  if [[ ! -v SKIP_VERIFY ]]; then
                    echo ">> [1/5] verifying embedded closure (NAR hashes, read-only)"
                    nix-store --verify-path $(nix-store -qR "${targetClosure}")
                  fi

                  echo ">> [2/5] partitioning (disko asks for the LUKS passphrase twice:"
                  echo "         enter + confirm; it is reused to open the volume)"
                  "${config.system.build.diskoScript}"

                  echo ">> [3/5] copying repo to /mnt/etc/nixos"
                  mkdir -p /mnt/etc/nixos
                  cp -a "${repoSource}"/. /mnt/etc/nixos/
                  chmod -R u+w /mnt/etc/nixos

                  echo ">> [4/5] installing system (offline: substituters disabled)"
                  nixos-install \
                    --root /mnt \
                    --closure "${targetClosure}" \
                    --no-channel-copy \
                    --no-root-passwd \
                    --option substitute false \
                    --option substituters "" \
                    --option connect-timeout 5

                  echo ">> [5/5] setting the login password for loss"
                  nixos-enter --root /mnt -c 'passwd loss'

                  sync
                  echo ">> done: remove the install media and reboot."
                  echo ">> after reboot: nixos-rebuild switch --flake /etc/nixos#${hostName}"
                '';
              };
            };

            environment.systemPackages = [
              pkgs.git
              pkgs.less
              (pkgs.writeShellScriptBin "mechrevo-install" ''exec /etc/install.sh "$@"'')
              (pkgs.writeShellScriptBin "install-guide" ''exec ${pkgs.less}/bin/less /etc/INSTALL.md'')
            ];

            users.motd = motd;
            # installation-device.nix 默认自动登录 nixos 用户，此处覆盖为 root 以便直接执行安装命令。
            services.getty.autologinUser = lib.mkForce "root";

            # 将目标系统闭包嵌入 ISO，开机时由 register-nix-paths 自动注册。
            isoImage.storeContents = [targetClosure];

            # 关闭 live 环境的无线网络和 SSH 服务，保持离线安装过程确定可控。
            networking.wireless.enable = lib.mkForce false;
            services.openssh.enable = lib.mkForce false;
          })
        ];
      };
    in
      live.config.system.build.isoImage;
  };
}
