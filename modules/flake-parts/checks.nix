# 本模块在 checks.<system>.den-invariants 下定义纯 Nix 架构不变量检查，运行只需数秒，不构建系统。
#
# 检查覆盖 5 条曾导致静默失效或递归回归的结构契约:
#   1. 规避 den #694，用户根切面例如 den.aspects.loss 的传递 includes 中禁止出现 nixos 类模块。
#   2. 同时包含 nixos 和 homeManager 或 user 类的混合切面，不得同时出现在宿主与用户的 includes 中。
#   3. 保持 entity 与 aspect 分层，host 元数据键 displays、gpu、storage、primaryDisplay 不得写在 den.aspects.<host> 上。
#   4. 所有 modules/hosts/<dir>/default.nix 都必须在 den.hosts 中注册。
#   5. overlays.default.local 求值时不能触发无限递归，并且只导出 pkgs/by-name/*。
{
  inputs,
  config,
  lib,
  ...
}: let
  # 递归收集切面树中满足谓词的节点名称。
  walkIncludes = depth: pred: asp:
    if depth > 12 || !(builtins.isAttrs asp)
    then []
    else
      (lib.optional (pred asp) (asp.name or "<aspect>"))
      ++ lib.concatLists (
        map (walkIncludes (depth + 1) pred) (
          if (asp ? includes) && builtins.isList asp.includes
          then asp.includes
          else []
        )
      );

  isMixed = asp: (asp ? nixos) && ((asp ? homeManager) || (asp ? user));

  # 从 den.hosts 提取全部宿主名称与对应的用户列表。
  hostEntries = lib.concatLists (
    lib.mapAttrsToList (
      _sys: hosts:
        lib.mapAttrsToList (
          hostName: hostCfg: {
            inherit hostName;
            users = builtins.attrNames (hostCfg.users or {});
          }
        )
        hosts
    )
    config.den.hosts
  );

  registeredHostNames = map (h: h.hostName) hostEntries;
  registeredUserNames = lib.unique (lib.concatLists (map (h: h.users) hostEntries));

  # 1. 用户根切面不得传递包含 nixos 类，用于规避 den #694，有效期至 2027-01-01。
  userNixosLeaks = lib.concatLists (
    map (
      uname: let
        uasp = config.den.aspects.${uname} or {};
      in
        map (hit: "${uname} -> ${hit}") (walkIncludes 0 (a: a ? nixos) uasp)
    )
    registeredUserNames
  );

  # 2. 同一混合切面不得在宿主与用户两侧同时 include。
  doubleIncludedMixed = lib.concatLists (
    map (
      h: let
        hostMixed = walkIncludes 0 isMixed (config.den.aspects.${h.hostName} or {});
      in
        lib.concatLists (
          map (
            uname: let
              userMixed = walkIncludes 0 isMixed (config.den.aspects.${uname} or {});
            in
              map (m: "${h.hostName} + ${uname}: ${m}") (
                builtins.filter (m: builtins.elem m hostMixed) userMixed
              )
          )
          h.users
        )
    )
    hostEntries
  );

  # 3. host entity 元数据键不得写在 den.aspects.<host> 上，否则会被静默忽略。
  entityOnlyKeys = ["displays" "gpu" "storage" "primaryDisplay"];
  aspectEntityLeaks = lib.concatLists (
    map (
      h: let
        asp = config.den.aspects.${h} or {};
      in
        map (k: "den.aspects.${h}.${k}") (builtins.filter (k: asp ? ${k}) entityOnlyKeys)
    )
    registeredHostNames
  );

  # 4. 每个 modules/hosts/<dir>/default.nix 都必须对应 den.hosts 中的注册项。
  hostDirs = builtins.attrNames (
    lib.filterAttrs (
      name: kind:
        kind == "directory" && builtins.pathExists (../hosts + "/${name}/default.nix")
    ) (builtins.readDir ../hosts)
  );
  unregisteredHosts = builtins.filter (d: !(builtins.elem d registeredHostNames)) hostDirs;

  # 5. 读取 pkgs/by-name 下的全部目录名作为期望的本地包列表。
  byNamePkgs = lib.sort builtins.lessThan (
    builtins.attrNames (
      lib.filterAttrs (_: kind: kind == "directory") (builtins.readDir ../../pkgs/by-name)
    )
  );
in {
  perSystem = {
    pkgs,
    system,
    ...
  }: let
    # Verify overlays.default does not recurse through either nixpkgs.overlays
    # or pkgs.extend, and exports exactly pkgs/by-name/*.
    overlayLocalNames = lib.sort builtins.lessThan (
      builtins.attrNames
      (import inputs.nixpkgs {
        inherit system;
        overlays = [config.flake.overlays.default];
        config.allowUnfree = true;
      }).local
    );
    extendLocalNames = lib.sort builtins.lessThan (
      builtins.attrNames
      ((import inputs.nixpkgs {
          inherit system;
          config.allowUnfree = true;
        }).extend
        config.flake.overlays.default).local
    );
    overlayMismatch =
      (
        if overlayLocalNames == byNamePkgs
        then []
        else [
          "overlays.default.local (${builtins.concatStringsSep ", " overlayLocalNames}) != pkgs/by-name (${builtins.concatStringsSep ", " byNamePkgs})"
        ]
      )
      ++ (
        if extendLocalNames == byNamePkgs
        then []
        else [
          "pkgs.extend overlays.default.local (${builtins.concatStringsSep ", " extendLocalNames}) != pkgs/by-name (${builtins.concatStringsSep ", " byNamePkgs})"
        ]
      );

    byNameMetaMissing =
      builtins.filter (
        name: let
          pkg = config.flake.packages.${system}.${name} or null;
          desc =
            if pkg == null
            then ""
            else (pkg.meta.description or "");
        in
          !(builtins.isString desc) || desc == ""
      )
      byNamePkgs;

    errors =
      (map (x: "[den-694] 用户切面传递包含 nixos 类 (请移到宿主 includes): ${x}") userNixosLeaks)
      ++ (map (x: "[double-mixed] 混合切面在宿主与用户两侧重复 include: ${x}") doubleIncludedMixed)
      ++ (map (x: "[entity-leak] host 元数据误写在 den.aspects 上 (请移到 den.hosts): ${x}") aspectEntityLeaks)
      ++ (map (x: "[unregistered-host] modules/hosts/${x}/default.nix 未在 den.hosts 注册") unregisteredHosts)
      ++ (map (x: "[overlay-local] ${x}") overlayMismatch)
      ++ (map (x: "[pkg-meta] pkgs/by-name/${x}/package.nix missing non-empty meta.description") byNameMetaMissing);
  in {
    checks.den-invariants =
      pkgs.runCommand "den-invariants" {
        errorReport = builtins.concatStringsSep "\n" errors;
        passAsFile = ["errorReport"];
      } ''
        if [ -s "$errorReportPath" ]; then
          echo "den-invariants 检查失败:" >&2
          cat "$errorReportPath" >&2
          exit 1
        fi
        echo "den-invariants ok (${toString (builtins.length registeredHostNames)} host, ${toString (builtins.length registeredUserNames)} user, ${toString (builtins.length byNamePkgs)} local pkgs)" > "$out"
      '';
  };
}
