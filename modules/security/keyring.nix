# Secret Service（org.freedesktop.secrets）由 gnome-keyring 提供，供 Electron safeStorage、
# libsecret 客户端和桌面 shell 的密码类插件统一取用。
#
# 两侧各负责一半:
#   - nixos 侧安装 daemon 与 PAM 模块，并在登录时解锁 login 密钥环。nixpkgs 的
#     services.gnome.gnome-keyring 模块已经包含下列动作，不要在别处重复声明:
#       environment.systemPackages = [pkgs.gnome-keyring]
#       services.dbus.packages = [pkgs.gnome-keyring pkgs.gcr_3]
#       xdg.portal.extraPortals = [pkgs.gnome-keyring]
#       security.pam.services.login.enableGnomeKeyring = true
#     本机登录走 greetd。nixpkgs 的 greetd 模块把 security.pam.services.greetd 设为
#     useDefaultRules = false，只保留 substack/include login 的规则，所以 pam_gnome_keyring
#     经 login 的栈生效。单独给 greetd 打开 enableGnomeKeyring 不会生成任何规则：
#     security/pam.nix 里该选项的 auth/password/session 规则全部位于
#     lib.optionalAttrs cfg.useDefaultRules 分支内，故此处不写这条无效配置。
#   - homeManager 侧把 gnome-keyring-daemon 作为 systemd 用户服务启动，
#     WantedBy = graphical-session-pre.target。umbriel.service 的 Wants 含
#     graphical-session-pre.target，start-umbriel 又把登录环境导入 systemd 用户管理器和
#     dbus 激活环境，因此该 unit 会随桌面会话启动。
#
# components 只开 secrets。ssh 组件会另起 SSH_AUTH_SOCK，与现有 SSH agent 方案冲突；
# pkcs11 组件在本机没有使用方。
#
# 解锁前提是 login 密钥环的密码与登录密码一致，否则 pam_gnome_keyring 无法解锁它。
# 这一条属于用户已有的 ~/.local/share/keyrings 状态，不在本文件配置范围内。
{
  lossilk.security._.keyring = {
    nixos = {
      services.gnome.gnome-keyring.enable = true;
    };

    homeManager = {
      services.gnome-keyring = {
        enable = true;
        components = ["secrets"];
      };
    };
  };
}
