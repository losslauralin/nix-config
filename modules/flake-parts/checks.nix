# 纯 Nix 架构不变量检查 (秒级、零系统构建), 挂入 checks.<system>.den-invariants。
#
# 覆盖 5 条曾导致静默失效或递归回归的结构契约:
#   1. den #694: 用户根切面 (如 den.aspects.loss) 传递 includes 中禁止出现 nixos 类模块
#   2. 混合切面不双重 include: 同一混合切面 (nixos + homeManager/user) 不得同时出现在宿主与用户 includes
#   3. entity/aspect 分层: host 元数据键 (displays/gpu/storage/primaryDisplay) 不得误写在 den.aspects.<host>
#   4. 宿主注册完备: modules/hosts/<dir>/default.nix 必须在 den.hosts 中注册
#   5. overlay 递归与命名空间边界: overlays.default.local 无无限递归且只导出 pkgs/by-name/*
{
  inputs,
  config,
  lib,
  ...
}: let
  # 递归收集切面树中满足谓词的节点名称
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

  # 从 den.hosts 提取全部 (hostName, userNames)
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

  # 1. 用户根切面不得传递包含 nixos 类 (den #694, 2027-01-01 到期)
  userNixosLeaks = lib.concatLists (
    map (
      uname: let
        uasp = config.den.aspects.${uname} or {};
      in
        map (hit: "${uname} -> ${hit}") (walkIncludes 0 (a: a ? nixos) uasp)
    )
    registeredUserNames
  );

  # 2. 同一混合切面不得在宿主与用户两侧同时 include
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

  # 3. host entity 元数据键不得误写在 den.aspects.<host> 上 (会被静默忽略)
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

  # 4. modules/hosts/<dir>/default.nix 必须对应 den.hosts 中的注册项
  hostDirs = builtins.attrNames (
    lib.filterAttrs (
      name: kind:
        kind == "directory" && builtins.pathExists (../hosts + "/${name}/default.nix")
    ) (builtins.readDir ../hosts)
  );
  unregisteredHosts = builtins.filter (d: !(builtins.elem d registeredHostNames)) hostDirs;

  # 5. pkgs/by-name/* 期望名单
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
    # 验证 overlays.default 不触发无限递归, 且 .local 精确等于 pkgs/by-name/*
    overlayLocalNames = lib.sort builtins.lessThan (
      builtins.attrNames
      (import inputs.nixpkgs {
        inherit system;
        overlays = [config.flake.overlays.default];
        config.allowUnfree = true;
      }).local
    );
    overlayMismatch =
      if overlayLocalNames == byNamePkgs
      then []
      else [
        "overlays.default.local (${builtins.concatStringsSep ", " overlayLocalNames}) != pkgs/by-name (${builtins.concatStringsSep ", " byNamePkgs})"
      ];

    errors =
      (map (x: "[den-694] 用户切面传递包含 nixos 类 (请移到宿主 includes): ${x}") userNixosLeaks)
      ++ (map (x: "[double-mixed] 混合切面在宿主与用户两侧重复 include: ${x}") doubleIncludedMixed)
      ++ (map (x: "[entity-leak] host 元数据误写在 den.aspects 上 (请移到 den.hosts): ${x}") aspectEntityLeaks)
      ++ (map (x: "[unregistered-host] modules/hosts/${x}/default.nix 未在 den.hosts 注册") unregisteredHosts)
      ++ (map (x: "[overlay-local] ${x}") overlayMismatch);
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
