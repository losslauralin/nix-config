# lossilk.gaming —— 游戏这族的切面: _.{min,max} 两档。
# min/max 的差别见文件内各段注释; host 通过 includes 选一档
# (mechrevo-nixos-noctalia 走 `gaming._.max`)。
{
  inputs,
  lossilk,
  ...
}: {
  flake-file.inputs.nix-gaming = {
    url = "github:fufexan/nix-gaming";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.flake-parts.follows = "flake-parts";
    inputs.git-hooks.follows = "git-hooks";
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
        # mangohud 的消费者不止 Steam: 任何只给 Proton/Wine 进程设了 MANGOHUD=1 的启动
        # 方式都能用它的 Vulkan implicit layer, 而 `/share/vulkan` 在
        # environment.pathsToLink 里 —— 所以 systemPackages 这一条就让 layer json 落到
        # 会话的 XDG_DATA_DIRS 上, 不用另写 hardware.graphics.extraPackages。
        pkgs.mangohud
        pkgs.protonplus
        # protontricks 上游自带 protontricks-launch.desktop, 它把
        # application/x-ms-dos-executable (以及 x-msi / x-bat / x-mswinurl) 声明成自己
        # 处理的类型 —— 于是「双击一个 .exe」会落到它身上: 它在
        # ~/.cache/protontricks/proton/Proton Experimental 里跑 wine, 并弹出「选择 Steam
        # 应用」让你挑一个游戏的前缀。protontricks-launch 的本职就是「在某个 Steam 游戏的
        # prefix 里跑 exe」, 那个问题本身合理, 但它不该是「双击 exe」的默认答案。这里只摘掉
        # 这份 .desktop 的文件关联: 二进制保留 (终端里照旧可用), 同包的
        # protontricks.desktop (GUI) 不动。哪天决定不再用 protontricks, 删掉这一项,
        # 这处 override 一并撤。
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
