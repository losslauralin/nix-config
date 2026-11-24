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

  # 对外发布本仓库的本地包 (pkgs/by-name/*) 的 overlay。
  # 按 den 的约定嵌在 `local` 下: pkgs.local.<name>, 不是铺在顶层。
  # 铺顶层会抢 nixpkgs 的同名属性 —— nixpkgs 里本来就有 `piliplus` (2.1.0),
  # 盖掉之后它在包集合里就没名字了, 而且读到 `pkgs.piliplus` 也分不清是本地
  # 那份还是 nixpkgs 那份。嵌一层则两个都在: pkgs.piliplus 仍是 nixpkgs 的,
  # 本地包一律走 pkgs.local.*。
  # 本仓库内部不消费它 (切面直接写 inputs.self.packages.${system}.<name>,
  # 来源显式), 这是给外部消费者的接口。
  # 形状是 attrset 字面量 `{ local = ...; }`, `withSystem` 在 *值* 位置 ——
  # 这点很关键: attrset 的名字 `local` 语法上就已知, 判 overlay 有没有覆盖
  # 某个属性时不需要求值到 `final.stdenv`。若把 `withSystem` 提到 attrset 外面
  # (返回 `withSystem ... ({local = ...})`), 返回值的形状就要先调用 `withSystem`
  # 才能知道, 而它的第一个参数是查表键必须被强制, 于是要 `final.stdenv`
  # → 又要本 overlay 的形状 → infinite recursion。
  # 所以这里用 `final` (den 文档的写法), 但结构必须是「返回 attrset 字面量」。
  # 只暴露 pkgs/by-name/* 对应的本地包, 不把 write-flake / mechrevo-installer-iso 等
  # 仓库内部构建产物泄漏进外部消费者的 pkgs.local 命名空间。
  flake.overlays = {
    default = final: _prev: {
      local = withSystem final.stdenv.hostPlatform.system (
        {config, ...}:
          lib.filterAttrs (name: _: builtins.elem name byNamePkgs) config.packages
      );
    };
  };
}
