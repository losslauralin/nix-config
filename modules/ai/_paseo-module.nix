# Paseo daemon 的 NixOS module —— 上游 nix/module.nix 的精简副本。
#
# 为什么抄进来而不 import `inputs.paseo.nixosModules`: 上游 module 默认用**它自己**的
# 包, 而我们用的是 nixpkgs 的 `pkgs.paseo` (有官方缓存)。两个来源就得同步版本, 否则
# module 的选项语义可能对不上 daemon, 而 flake 没有表达这种关系的机制。抄进来以后
# 包和 module 都只由 nixpkgs 驱动, 没有可对不上的东西, 也就不再需要那个 input。
#
# 来源: https://github.com/getpaseo/paseo/blob/v0.15.0/nix/module.nix (Apache-2.0)
#
# 只保留了本配置用到 (或直接相关) 的选项, 上游的 hostnames / relay.mode / settings
# 没有抄: 需要时照上面的链接补, 或者直接用 `environment` 传对应的 PASEO_* 变量。
# 上游改 module 不会自动传过来 —— 升级 paseo 时顺手看一眼那个文件。
#
# 文件名以 `_` 开头是故意的: import-tree 跳过含 `/_` 的路径, 这个文件由
# modules/ai/paseo.nix 显式 import, 不是独立切面。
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
          # mkForce 盖掉 NixOS systemd module 给的默认 PATH (只有 coreutils 等)。agent
          # 进程由 daemon 拉起, 要能看到用户的 profile 里的 CLI。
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

        # Graceful shutdown (server handles SIGTERM with a 10s timeout)
        KillSignal = "SIGTERM";
        TimeoutStopSec = 15;
      };
    };

    environment.systemPackages = [cfg.package];

    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [cfg.port];
  };
}
