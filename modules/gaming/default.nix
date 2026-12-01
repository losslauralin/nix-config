# 游戏能力切面，提供 min 和 max 两档配置。
# 宿主通过 includes 选择一档，mechrevo-nixos-noctalia 使用 gaming._.max。
{
  inputs,
  lossilk,
  ...
}: {
  flake-file.inputs.nix-gaming = {
    url = "github:fufexan/nix-gaming";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.flake-parts.follows = "flake-parts";
  };

  lossilk.gaming._.min = {host, ...}: let
    display = host.primaryDisplay;
  in {
    nixos = {
      config,
      lib,
      pkgs,
      ...
    }: {
      boot.kernelModules = ["ntsync"];
      hardware.graphics.enable32Bit = true;

      services.udev.packages = [
        (pkgs.writeTextFile {
          name = "ntsync-udev-rules";
          text = ''KERNEL=="ntsync", MODE="0660", TAG+="uaccess"'';
          destination = "/etc/udev/rules.d/70-ntsync.rules";
        })
      ];

      assertions = [
        {
          assertion = lib.versionAtLeast config.boot.kernelPackages.kernel.version "6.14";
          message = "lossilk.gaming._.min requires Linux 6.14+ for ntsync.";
        }
      ];

      environment.systemPackages = [
        pkgs.heroic
        pkgs.umu-launcher
      ];

      programs = {
        steam = {
          enable = true;
          # The FHS sandbox mounts a private /tmp, so anything Steam launches there
          # (xdg-open, and then the default handler it execs) cannot see the host /tmp.
          # Chrome keeps its single-instance socket in /tmp, so a link opened from Steam
          # started a second full browser on the same profile and left it locked against
          # the running one. nixpkgs keeps privateTmp overridable for this interop case;
          # upstream states the same failure for steam-run and PROTON_DUMP_DEBUG_COMMANDS
          # in NixOS/nixpkgs#381923.
          package = pkgs.steam.override {privateTmp = false;};
          extraCompatPackages = [
            pkgs.proton-ge-bin
            pkgs.steamtinkerlaunch
          ];
        };

        gamescope = {
          enable = true;
          args = lib.optionals (display != null) ([
              "-W ${toString display.width}"
              "-H ${toString display.height}"
              "-r ${toString display.refresh}"
              "-O ${display.name}"
              "-f"
            ]
            ++ lib.optionals (display.vrr != false) [
              "--adaptive-sync"
            ]);
        };
      };
    };
  };

  lossilk.gaming._.max = {
    includes = [
      lossilk.gaming._.min
    ];

    nixos = {pkgs, ...}: {
      imports = [
        inputs.nix-gaming.nixosModules.platformOptimizations
        inputs.nix-gaming.nixosModules.pipewireLowLatency
      ];

      hardware = {
        opentabletdriver.enable = true;
        graphics.extraPackages = [
          inputs.nix-gaming.packages.${pkgs.stdenv.hostPlatform.system}.low-latency-layer
        ];
      };

      services.pipewire.lowLatency = {
        enable = true;
        quantum = 512;
      };

      programs.steam = {
        platformOptimizations.enable = true;
        remotePlay.openFirewall = true;
        localNetworkGameTransfers.openFirewall = true;
      };

      environment.systemPackages = [
        pkgs.lsfg-vk
        pkgs.lsfg-vk-ui
        pkgs.ludusavi
        # 任何给 Proton 或 Wine 进程设置 MANGOHUD=1 的启动方式都会使用 mangohud 的 Vulkan implicit layer。
        # 因为 environment.pathsToLink 包含 `/share/vulkan`，把 mangohud 放进 systemPackages 就会把 layer json 暴露到会话的 XDG_DATA_DIRS，不需要再加进 hardware.graphics.extraPackages。
        pkgs.mangohud
        pkgs.protonplus
        # 上游 protontricks 自带 protontricks-launch.desktop，它注册了 application/x-ms-dos-executable、x-msi、x-bat 和 x-mswinurl 的文件关联。
        # 保留该条目会导致双击 .exe 文件时调用 protontricks-launch 并弹出 Steam 游戏前缀选择窗口。
        # 这里只删除 protontricks-launch.desktop，保留命令行二进制文件和 protontricks.desktop 图形界面入口。
        # 未来移除 protontricks 时一并删除这段 overrideAttrs。
        (pkgs.protontricks.overrideAttrs (old: {
          postInstall =
            (old.postInstall or "")
            + ''
              rm -f $out/share/applications/protontricks-launch.desktop
            '';
        }))
        pkgs.r2modman
        pkgs.winetricks
      ];
    };
  };
}
