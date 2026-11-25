{
  inputs,
  lib,
  ...
}: let
  iconTheme = "Papirus-Light";
in {
  flake-file.inputs.catppuccin = {
    url = "github:catppuccin/nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  # nix-colors 依赖 nixpkgs-lib 而非 nixpkgs。
  # 本 flake 没有根级的 nixpkgs-lib input，因此指向 flake-parts 的那一份以共用节点，
  # 不在 flake.lock 中新增重复节点。
  flake-file.inputs.nix-colors = {
    url = "github:misterio77/nix-colors";
    inputs.nixpkgs-lib.follows = "flake-parts/nixpkgs-lib";
  };

  lossilk.desktop._.appearance._.catppuccin = flavor: accent: {
    nixos = {
      imports = [
        inputs.catppuccin.nixosModules.default
      ];

      catppuccin = {
        enable = true;
        autoEnable = true;
        # 开启上游二进制缓存后，该选项会自动向 nix.settings 写入 catppuccin.cachix.org
        # 和官方公钥，无需手动配置公钥。
        # 构建期依赖 catppuccin-whiskers 已位于 cache.nixos.org，启用此缓存用于拉取
        # 上游提供的其余构建产物。
        cache.enable = true;
        inherit flavor accent;
      };
    };

    homeManager = {pkgs, ...}: {
      imports = [
        inputs.catppuccin.homeModules.catppuccin
        inputs.nix-colors.homeManagerModule
      ];

      catppuccin = {
        enable = true;
        autoEnable = true;
        inherit flavor accent;
        wezterm.apply = true;
        kvantum.enable = false;
        qt5ct.enable = true;
      };

      colorScheme = inputs.nix-colors.colorSchemes."catppuccin-${flavor}";

      home.sessionVariables.QS_ICON_THEME = iconTheme;
      systemd.user.sessionVariables.QS_ICON_THEME = iconTheme;

      qt = {
        platformTheme.name = "qtct";
        kde.settings.kdeglobals = {
          Icons.Theme = iconTheme;
          UiSettings = {
            ColorScheme = "catppuccin-${flavor}-${accent}";
            IconTheme = iconTheme;
          };
        };
        qt5ctSettings.Appearance = {
          icon_theme = iconTheme;
          style = "Fusion";
        };
        qt6ctSettings.Appearance = {
          icon_theme = iconTheme;
          style = "Fusion";
        };
      };

      gtk = {
        enable = true;
        iconTheme = {
          name = lib.mkDefault iconTheme;
          package = lib.mkDefault pkgs.papirus-icon-theme;
        };
        gtk3.theme = {
          name = "adw-gtk3";
          package = pkgs.adw-gtk3;
        };
      };
    };
  };
}
