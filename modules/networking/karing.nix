# lossilk.networking._.karing 提供 Karing 桌面代理客户端与 TUN 所需特权 helper。
#
# 本地包 pkgs/by-name/karing 重打包官方 .deb。这里通过 nixos 侧 security.wrappers 生成
# root 所有且带 setuid 的 /run/wrappers/bin/karingService；包内 share/karing/karingService
# 指向该 wrapper，供 Karing 的 isServiceAuthorized 检查并启动 TUN helper。
#
# 该切面同时含 nixos 的 wrapper 声明与 homeManager 的用户包/自启动配置，属于混合切面，
# 按仓库约定只包含在宿主 includes 中，由 loss 的 den.batteries.host-aspects 投影到用户侧。
{
  lossilk.networking._.karing = {
    nixos = {pkgs, ...}: let
      serviceLink = "${pkgs.local.karing}/share/karing/karingService";
    in {
      security.wrappers.karingService = {
        source = "${pkgs.local.karing}/libexec/karing/karingService";
        owner = "root";
        group = "root";
        setuid = true;
        setgid = true;
        permissions = "u+rwx,g+rx,o+rx";
      };

      # Karing checks the store symlink itself rather than only the resolved target,
      # so it still invokes sudo chown/chmod on every reconnect even when the wrapper
      # is already 6755 root:root. Allow only these two exact commands passwordlessly.
      security.sudo.extraRules = [
        {
          groups = ["wheel"];
          runAs = "root";
          commands = [
            {
              command = "/run/current-system/sw/bin/chown root\\:root ${serviceLink}";
              options = ["NOPASSWD"];
            }
            {
              command = "/run/current-system/sw/bin/chmod +sx ${serviceLink}";
              options = ["NOPASSWD"];
            }
          ];
        }
      ];
    };

    homeManager = {pkgs, ...}: {
      home.packages = [pkgs.local.karing];

      xdg.autostart.entries = [
        "${pkgs.local.karing}/share/applications/karing.desktop"
      ];
    };
  };
}
