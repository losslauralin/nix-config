{
  lib,
  fetchurl,
  stdenvNoCC,
  unzip,
}: let
  # 大模型语法包的快照 tag = 上游 asset 的更新时刻 (GMT+8, YYYYmmddHHMMSS)。
  # 快照 release 不可变, 所以下面 URL 与 hash 一起钉死; 换版本 = 换这个 tag。
  gramSnapshot = "20261118220543";
in
  stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "rime-wanxiang";
    version = "18.1.14";

    srcs = [
      (fetchurl {
        # 墨奇辅助码增强版 (Pro) 完整配置包: 含词库/schema/lua, 支持任意双拼挂载.
        url = "https://github.com/amzxyz/rime-wanxiang/releases/download/v${finalAttrs.version}/rime-wanxiang-moqi-fuzhu.zip";
        hash = "sha256-qCbPxP9GzFSE6+R5eIRyBWBqOTHe5Bk9GBANDq2z+R0=";
      })
      (fetchurl {
        # 大模型语法包 (必装组件): 所有版本用户均必须下载, 与方案文件放一起.
        # 走 OrdChaos/RIME-LMDG.snapshot 的快照 release, 不直连上游: 上游把它挂在滚动
        # tag `LTS` 下原地重传, 没有版本号也没有历史, 内容一变仓库里的 hash 就烂一次
        # (2026-10-01、2026-10-09 各中过一次), 而 nix 要等构建时把 400 MB 下完才报
        # mismatch。2026-11-18 上游更直接把 hans 这个 asset 从 LTS 里删了 (仓库同时改名
        # amzxyz/rime-wanxiang-data), 老 URL 现在 404 —— 滚动源连"下次还在"都不保证。
        # 快照 tag 不可变, asset digest 由 GitHub 直接给出, 所以 check / 重钉都不用下载;
        # 代价是镜像自己也要读上游那个 asset, 上游不恢复就停在这个 tag 上。
        url = "https://github.com/OrdChaos/RIME-LMDG.snapshot/releases/download/${gramSnapshot}/wanxiang-lts-zh-hans.gram";
        hash = "sha256-6d3VAbfVNrxeoTRvj5AK5JpxmgW+NJ4KF8sn5xcUPKU=";
      })
    ];

    nativeBuildInputs = [unzip];

    unpackPhase = ''
      runHook preUnpack

      unzip -q "$(echo $srcs | cut -d' ' -f1)" -d wanxiang
      cp "$(echo $srcs | cut -d' ' -f2)" wanxiang/wanxiang-lts-zh-hans.gram

      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out/share/rime-data
      cp -r wanxiang/. $out/share/rime-data/

      runHook postInstall
    '';

    # 故意不写 passthru.updateScript: `nix-update-script {}` 展开出来就是一个裸的
    # nix-update 可执行文件（不带 --flake / 不带 attr / 不带 --url），它按 nix-update
    # 的 run_update_script 契约在包目录里跑、从 UPDATE_NIX_ATTR_PATH 取属性名，而且
    # nix-update 只读 `pkg.src`。本包是 `srcs` 两源、其中一个的 tag 不是 nix-update 认的
    # 版本号，那条路既走不到也更新不了任何东西 —— 挂着只会让人以为这里有自动化。
    # 升级路径是 scripts/rime-wanxiang-pins.sh。

    meta = {
      description = "Wanxiang Rime data (Moqi auxiliary codes) with LTS grammar model";
      longDescription = ''
        万象拼音 Pro (墨奇辅助码) 完整配置包, 直接来自上游 GitHub release:
        rime-wanxiang-moqi-fuzhu.zip, 加上 OrdChaos/RIME-LMDG.snapshot 的
        wanxiang-lts-zh-hans.gram 大模型语法包快照 (nixpkgs 不打包此文件).

        双拼类型通过 wanxiang_pro.schema.yaml 的
        `wanxiang_algebra:/pro/<双拼方案>` 切换 (默认自然码).
      '';
      homepage = "https://github.com/amzxyz/rime-wanxiang";
      downloadPage = "https://github.com/amzxyz/rime-wanxiang/releases";
      changelog = "https://github.com/amzxyz/rime-wanxiang/releases/tag/v${finalAttrs.version}";
      license = lib.licenses.cc-by-40;
      maintainers = [];
      platforms = lib.platforms.all;
    };
  })
