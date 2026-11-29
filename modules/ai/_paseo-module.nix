# 这个文件是 Paseo daemon 的 NixOS module，精简自上游 nix/module.nix。
#
# 这里没有直接 import inputs.paseo.nixosModules。上游 module 默认使用自己仓库构建的包，
# 而本配置使用带官方缓存的 nixpkgs 中的 pkgs.paseo。如果 module 和包分属两个来源，
# 两者需要手动同步版本，否则选项语义可能与 daemon 不匹配，flake 本身也无法约束这种同步关系。
# 改为本地维护后，包和 module 都以 nixpkgs 的版本为准，不再需要额外的 paseo flake input。
#
# 源码来自 https://github.com/getpaseo/paseo/blob/v0.15.0/nix/module.nix，采用 Apache-2.0 协议。
#
# 这里只保留本配置用到或直接相关的选项，未包含上游的 hostnames、relay.mode 和 settings。
# 需要这些选项时可以参考上面的链接补齐，或者通过 environment 传入对应的 PASEO_* 环境变量。
# 上游改动不会自动同步过来，升级 paseo 时需要对照上游文件检查差异。
#
# 文件名以 _ 开头是因为 import-tree 会跳过包含 /_ 的路径。
# 这个文件由 modules/ai/paseo.nix 显式 import，不是独立切面。
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.paseo;
in {
  options.services.paseo = {
    enable = lib.mkEnableOption "Paseo, a self-hosted daemon for AI coding agents";

    package = lib.mkPackageOption pkgs "paseo" {};

    user = lib.mkOption {
      type = lib.types.str;
      default = "paseo";
      description = "User account under which Paseo runs.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "paseo";
      description = "Group under which Paseo runs.";
    };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default =
        if cfg.user == "paseo"
        then "/var/lib/paseo"
        else "/home/${cfg.user}/.paseo";
      defaultText = lib.literalExpression ''
        if cfg.user == "paseo"
        then "/var/lib/paseo"
        else "/home/''${cfg.user}/.paseo"
      '';
      description = "Directory for Paseo state (PASEO_HOME). Stores agent data, config, and logs.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 6767;
      description = "Port for the Paseo daemon to listen on.";
    };

    listenAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Address for the Paseo daemon to bind to.";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether to open the firewall for the Paseo daemon port.";
    };

    relay.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to use the upstream relay for remote access. When false, the
        daemon runs with `--no-relay` and only accepts direct connections.
      '';
    };

    inheritUserEnvironment = lib.mkOption {
      type = lib.types.bool;
      default = cfg.user != "paseo";
      defaultText = lib.literalExpression ''cfg.user != "paseo"'';
      description = ''
        Whether to include the user's profile PATH in the service environment,
        so agents the daemon spawns can find user-installed tools (git, ssh,
        claude, ...).
      '';
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      example = lib.literalExpression ''
        {
          PASEO_WEB_UI_ENABLED = "true";
        }
      '';
      description = "Extra environment variables for the Paseo daemon.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.users.${cfg.user} = lib.mkIf (cfg.user == "paseo") {
      isSystemUser = true;
      inherit (cfg) group;
      home = cfg.dataDir;
    };

    users.groups.${cfg.group} = lib.mkIf (cfg.group == "paseo") {};

    systemd.tmpfiles.rules = [
      "d ${cfg.dataDir} 0700 ${cfg.user} ${cfg.group} - -"
    ];

    systemd.services.paseo = {
      description = "Paseo - self-hosted daemon for AI coding agents";
      after = ["network.target"];
      wantedBy = ["multi-user.target"];

      environment =
        {
          PASEO_HOME = cfg.dataDir;
          PASEO_LISTEN = "${cfg.listenAddress}:${toString cfg.port}";
        }
        // lib.optionalAttrs cfg.inheritUserEnvironment {
          # 使用 mkForce 覆盖 NixOS systemd module 默认的最小 PATH，默认路径只包含 coreutils 等基础工具。
          # daemon 启动的 agent 进程需要调用用户 profile 中的 CLI 工具。
          PATH = lib.mkForce (lib.concatStringsSep ":" (
            lib.optionals (cfg.user != "paseo") [
              "/home/${cfg.user}/.nix-profile/bin"
              "/home/${cfg.user}/.local/state/nix/profile/bin"
            ]
            ++ [
              "/etc/profiles/per-user/${cfg.user}/bin"
              "/run/current-system/sw/bin"
              "/run/wrappers/bin"
              "/nix/var/nix/profiles/default/bin"
            ]
          ));
        }
        // cfg.environment;

      serviceConfig = {
        Type = "simple";
        User = cfg.user;
        Group = cfg.group;

        ExecStart =
          "${cfg.package}/bin/paseo-server"
          + lib.optionalString (!cfg.relay.enable) " --no-relay";

        Restart = "on-failure";
        RestartSec = 5;

        # 服务端收到 SIGTERM 后有 10 秒清理超时，TimeoutStopSec 设为 15 秒以等待进程正常退出。
        KillSignal = "SIGTERM";
        TimeoutStopSec = 15;
      };
    };

    environment.systemPackages = [cfg.package];

    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [cfg.port];
  };
}
