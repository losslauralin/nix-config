# lossilk.desktop._.greeter._.noctalia-greeter 提供基于 greetd 的 Noctalia Greeter 能力。
#
# Noctalia Greeter 是 "The Noctalia Family" 的第三个组件，提供 greetd 登录界面。
# 它与 Noctalia shell 共用壁纸、调色板和字体，开机到进入桌面的外观保持一致。
# 它自带 wlroots compositor，由 greetd 启动 noctalia-greeter-session，独立于桌面 compositor。
#
# 本切面使用 nixpkgs 原生 `services.displayManager.noctalia-greeter` 模块，该模块执行以下操作：
#   - 自动启用 greetd、Polkit 和 AccountsService，并接管 greetd 的 default_session
#   - 将 settings 写入 /var/lib/noctalia-greeter/greeter.toml，Nix 侧按 host schema 设置 XKB 布局
#   - 登录界面将上次选择的会话保存在 sync.toml 中，本切面只设置默认会话
#   - 将 cursorTheme 指定的包自动加入 environment.systemPackages
#
# Umbriel session 由 compositor 切面通过 `programs.umbriel` 注册到
# `services.displayManager.sessionPackages`，greeter 随后发现该会话。
#
# 上游文档：
#   - NixOS 声明式安装，见 https://docs.noctalia.dev/greeter/installation/
#   - 显示器 [output] 节，见 https://docs.noctalia.dev/greeter/displays/
#   - 外观同步，见 https://docs.noctalia.dev/greeter/sync/
#
# greeter 自身是通用的，会列出 sessionPackages 中所有会话的 Name= 字段。
# `settings.session.default` 只是默认选中项，不是白名单。
# 当前登录界面只显示一个会话，本机执行 `noctalia-greeter sessions` 输出 `Umbriel`。
#
# AGENTS.md 将本仓库支持的桌面路线限定为 `lossilk.desktop._.umbriel-noctalia-desktop`，
# 包含 Umbriel、Noctalia shell 和 Noctalia Greeter，原文为 "Not a free compositor/shell matrix"。
# 如需增加第二个会话，必须先修改该路线决策，而不是修改此文件。
#
# 增加多会话前需注意一项上游限制。nixpkgs 模块经 systemd-tmpfiles 的 "L+" 覆盖式符号链接生成 greeter.toml。
# 模块注释写明它 "can contain some state, like the most recently used session, which will be clobbered on every activation and boot"。
# 因此这里的 `session.default` 会在每次 rebuild 或开机时重写回去。
# 单会话时无影响。如果存在第二个会话，用户在登录界面选择并存入 sync.toml 的默认会话状态会在每次激活后被覆盖。
# 这是已知的上游限制，该状态本应存放在独立文件中，不是本仓库配置错误。
#
# 依据 https://docs.noctalia.dev/greeter/sync/ 的说明，外观同步只写入 sync.toml，从不覆盖 greeter.toml。
# 因此上述覆盖行为不会影响已同步的壁纸、调色板和 layout。
_: {
  lossilk.desktop._.greeter._.noctalia-greeter.nixos = {
    lib,
    pkgs,
    host,
    ...
  }: {
    # nixpkgs 的 services.greetd 默认使用 Type=idle，防止字符界面登录器被开机日志覆盖。
    # 该设置会让 greetd 等待 NetworkManager-wait-online 和 tailscaled 完成。本机实测该等待产生约 3.9 秒延迟。
    # Noctalia Greeter 运行在独立 DRM 会话中，将类型改为 simple 后会在 systemd-user-sessions.service 就绪时启动。
    systemd.services.greetd.serviceConfig.Type = lib.mkForce "simple";

    services.displayManager.noctalia-greeter = {
      enable = true;

      # 此配置让登录界面光标与桌面一致。
      # 桌面侧在 desktop/compositor/umbriel.nix 中通过 Home Manager 的 home.pointerCursor 设为 phinger-cursors-dark。
      # 该配置依赖 Home Manager 侧的包和 ~/.icons/default。
      # greeter 使用独立的 greeter 账号，在 Home Manager 之前启动独立会话。
      # 它无法读取这两项配置，因此必须在此单独指定。
      # 若不指定，模块会回退到默认的 Adwaita，导致登录界面与桌面的指针样式不一致。
      #
      # 本仓库只在 Home Manager 侧安装了 phinger-cursors，未将其加入系统包。
      # 这里必须指定 `package`，模块随后会将其加入 environment.systemPackages。
      # name 选用 dark 以与桌面保持一致。这里的 light 和 dark 指指针自身颜色，不是桌面配色。
      cursorTheme = {
        name = "phinger-cursors-dark";
        package = pkgs.phinger-cursors;
      };

      # 此项控制 Noctalia Settings 中 Security 菜单下 Noctalia Greeter 的 Sync Now 免密码外观同步。
      # 留空表示每次同步都会弹出管理员认证窗口。上游文档支持这种长期模式，原文如下：
      #   "Passwordless authorization is entirely optional... That authenticated
      #    workflow is a supported long-term mode, not a migration step that users
      #    are expected to replace."
      # 认证窗口要求桌面会话存在 polkit agent。Noctalia 在 desktop/shell/noctalia.nix 中通过 shell.polkit_agent 提供该服务，因此认证流程可用。
      passwordlessSyncUsers = [];

      settings = {
        # 该值取自 desktop entry 的 Name= 字段，不是 .desktop 文件名，且不区分大小写。
        session.default = "Umbriel";
        keyboard = {
          layout = "us";
          numlock = true;
        };

        # 显示器输出必须与桌面会话的分辨率、刷新率和缩放比例一致。
        # 如果不显式配置，greeter 会使用 EDID 推荐模式，并按 EDID 物理尺寸自动计算上限为 2 的缩放比例。
        # 桌面会话使用 2560x1600@240 和 1.35 缩放。两者不一致会在登录时额外触发一次 modeset，并引起画面尺寸跳变。
        # 上游文档原文如下：
        #   "Match the resolution and refresh rate to the desktop session to
        #    avoid an unnecessary mode change when logging in."
        #
        # 这些值取自 host spec 的 displays fact，与 compositor 切面同源，两处不会漂移。
        # 连接器名称取自 host fact 的键，例如 eDP-1。
        #
        # 此处使用上游的全局形式，包含 width、height、refresh_rate 和 scale，只能描述单个输出。
        # 多屏场景需要改用映射形式，例如 "DP-1:120; HDMI-A-1:60" 或 "DP-1:1; DP-2:1.25"，并为 host fact 增加每屏配置。
        # 启用多屏时应在此处补全逻辑，不要只取第一个输出。
        output =
          if host.displays == {}
          then {}
          else let
            connector = builtins.head (builtins.attrNames host.displays);
            display = host.displays.${connector};
          in {
            name = connector;
            inherit (display) width height;
            # host fact 的 refresh 字段为浮点数，例如 240.0。
            refresh_rate = display.refresh;
            scale = display.scaling;
          };
      };
    };
  };
}
