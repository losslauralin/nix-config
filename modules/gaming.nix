{
  inputs,
  lossilk,
  ...
}: {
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
        # mangohud 的消费者不止 Steam: apps._.shorin-proton-wrapper 的 --mangohud 只给
        # Proton 进程设 MANGOHUD=1, 叠加层本身来自这个包的 Vulkan implicit layer, 而
        # `/share/vulkan` 在 environment.pathsToLink 里 —— 所以 systemPackages 这一条就
        # 让 layer json 落到会话的 XDG_DATA_DIRS 上, 不用另写 hardware.graphics.extraPackages。
        pkgs.mangohud
        pkgs.protonplus
        # protontricks 上游自带 protontricks-launch.desktop, 它把
        # application/x-ms-dos-executable (以及 x-msi / x-bat / x-mswinurl) 声明成自己
        # 处理的类型 —— 于是「双击一个 .exe」有了两个候选处理程序, 而实测赢的是它:
        # 双击 instyomi.exe 起来的是 `protontricks-launch --no-term <exe>` (父进程是会话的
        # systemd --user, 即桌面按 .desktop 启动的), 它在
        # ~/.cache/protontricks/proton/Proton Experimental 里跑 wine, 并弹出「选择 Steam
        # 应用」让你挑一个游戏的前缀。protontricks-launch 的本职就是「在某个 Steam 游戏的
        # prefix 里跑 exe」, 所以它必须先知道是哪一个 —— 那个问题本身合理, 但它不该是
        # 「双击 exe」的答案。这里只摘掉这份 .desktop 的文件关联: 二进制保留 (终端里照旧
        # 可用), 同包的 protontricks.desktop (GUI) 不动。
        # wrapper 那半边查过是就位的 (apps._.shorin-proton-wrapper): 它的 .desktop 在
        # /etc/profiles/per-user/loss/share/applications/ 下, mimeinfo.cache 也建了索引,
        # 机器级默认关联 (xdg.mime.defaultApplications) 写的就是它 —— 输的不是"没装上",
        # 而是候选排序里那一票, 所以要让这个位置只剩一个候选。
        # 生效顺序: 这一处要 os-switch 才进系统; 而实测让双击 exe 真正落到 wrapper 的,
        # 是用户级 ~/.config/mimeapps.list 里手加的三行 (机器级那条没赢, 原因未查明)。
        # 所以这一处是双重保险 —— 万一那份用户级文件被 GNOME 重写, 这里保证也不会再轮到
        # protontricks。哪天决定不再用 protontricks, 删掉这一项, 这处 override 一并撤。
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
