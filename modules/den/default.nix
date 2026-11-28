# Den 主入口，配置框架导入、namespace 和全局默认切面。
{
  inputs,
  config,
  den,
  lib,
  ...
}: {
  _module.args.__findFile = den.lib.__findFile;

  imports = [
    inputs.den.flakeModule
    (inputs.den.namespace "lossilk" true)
  ];

  # host 到 user 的拓扑由 den 内建的 host-to-users policy 处理。
  # user 主切面的 includes 会在 user resolution 中解析，并作为 nixos contribution 汇回 host。
  # 此处不全局启用 host-aspects，因为它只负责把 host aspect tree 中的 homeManager 和
  # hjem 等 user.classes 投影给 user，并不决定 user includes 是否生效。
  den.default = {
    includes = [
      den.batteries.define-user
      den.batteries.hostname

      ({class, ...}: {
        ${
          if class == "nixos"
          then "nixos"
          else null
        } = {
          nixpkgs.config.allowUnfree = true;
          nixpkgs.overlays = [config.flake.overlays.default];
          system.stateVersion = "26.05";
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
        };
        ${
          if class == "darwin"
          then "darwin"
          else null
        } = {
          nixpkgs.config.allowUnfree = true;
          nixpkgs.overlays = [config.flake.overlays.default];
          system.stateVersion = 6;
        };
      })

      (_: {
        homeManager = {
          programs.home-manager.enable = true;
          home.stateVersion = "26.05";
        };
      })
    ];
  };

  den.schema.user.classes = lib.mkDefault ["user" "homeManager"];
}
