{
  inputs,
  lib,
  withSystem,
  ...
}: let
  byNamePkgs = builtins.attrNames (
    lib.filterAttrs (_: kind: kind == "directory") (builtins.readDir ../../pkgs/by-name)
  );
in {
  systems = ["x86_64-linux"];

  imports = [
    inputs.pkgs-by-name-for-flake-parts.flakeModule
  ];

  perSystem = {system, ...}: {
    _module.args.pkgs = import inputs.nixpkgs {
      inherit system;
      overlays = [];
      config = {
        allowUnfreePredicate = _pkg: true;
      };
    };

    pkgsDirectory = ../../pkgs/by-name;
  };

  # 对外发布本仓库 pkgs/by-name 下的本地包 overlay。
  # 按 den 的约定嵌套在 pkgs.local.<name> 下，不直接平铺到顶层。
  # 平铺到顶层会覆盖 nixpkgs 同名属性，例如 nixpkgs 自带 piliplus 2.1.0，覆盖后会丢失原包名且难以区分来源。
  # 嵌套一层后，pkgs.piliplus 仍指向 nixpkgs 版本，本地包统一通过 pkgs.local 访问。
  # 本仓库通过 den.default 将此 overlay 注入 nixpkgs.overlays，使内部切面与外部消费者统一通过 pkgs.local.<name> 访问本地包。
  # 返回值必须是 attrset 字面量 `{ local = ...; }`，让 `withSystem` 留在值的位置。
  # 这样属性名 `local` 在语法阶段就已确定，判断 overlay 是否覆盖某个属性时无需对 `final.stdenv` 求值。
  # 如果把 `withSystem` 提到 attrset 外面，求值器必须先调用 `withSystem` 并强制计算 `final.stdenv`，从而再次请求本 overlay 的形状并触发无限递归。
  # 因此这里沿用 den 文档的 `final` 写法，但固定返回 attrset 字面量。
  # 只导出 pkgs/by-name 对应的本地包，避免把 write-flake 或 mechrevo-installer-iso 等内部构建产物暴露到外部消费者的 pkgs.local 命名空间。
  flake.overlays = {
    default = final: _prev: {
      local = withSystem final.stdenv.hostPlatform.system (
        {config, ...}:
          lib.filterAttrs (name: _: builtins.elem name byNamePkgs) config.packages
      );
    };
  };
}
