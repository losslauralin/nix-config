{
  lib,
  callPackage,
  stdenvNoCC,
  unzip,
}: let
  rel = callPackage ../../lib/fetchGitHubRelease.nix {} ./source.json;
in
  stdenvNoCC.mkDerivation {
    pname = "rime-wanxiang";
    inherit (rel) version src;

    nativeBuildInputs = [unzip];

    unpackPhase = ''
      runHook preUnpack

      unzip -q "$src" -d wanxiang

      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out/share/rime-data
      cp -r wanxiang/. $out/share/rime-data/

      runHook postInstall
    '';

    # 升级本包应运行 `just up rime-wanxiang`，由 scripts/up-pkgs.py 查询 `gh api repos/amzxyz/rime-wanxiang/releases/latest`。
    # 该脚本将 asset `rime-wanxiang-moqi-fuzhu.zip` 的 digest 转为 SRI 并写回同目录 source.json。
    # 该过程只读取元数据，不下载 30 MB 的压缩包。
    # 大模型语法包由 pkgs/by-name/rime-wanxiang-gram 单独提供，因为它的 tag 使用上游文件更新时间，与本包版本号相互独立。
    # 升级后需要人工核对 modules/desktop/input/fcitx5-rime-wanxiang.nix 中按索引编写的 `switches/@N/reset`。
    # 上游增删开关会改变这些索引位置。

    meta = {
      description = "Wanxiang Rime data (Moqi auxiliary codes)";
      longDescription = ''
        万象拼音 Pro (墨奇辅助码) 完整配置包, 直接来自上游 GitHub release:
        rime-wanxiang-moqi-fuzhu.zip。

        大模型语法包 wanxiang-lts-zh-hans.gram 不在这里, 由同目录的
        rime-wanxiang-gram 单独提供 —— 两个源的发布节奏不同, 合在一个派生里
        只会让更新互相拖住。

        双拼类型通过 wanxiang_pro.schema.yaml 的
        `wanxiang_algebra:/pro/<双拼方案>` 切换 (默认自然码).
      '';
      homepage = "https://github.com/amzxyz/rime-wanxiang";
      inherit (rel) downloadPage changelog;
      license = lib.licenses.cc-by-40;
      maintainers = [];
      platforms = lib.platforms.all;
    };
  }
