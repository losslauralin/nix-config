{
  lib,
  fetchurl,
  stdenvNoCC,
  unzip,
  nix-update-script,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "rime-wanxiang";
  version = "18.2.1";

  src = fetchurl {
    # 墨奇辅助码增强版 Pro 完整配置包，包含词库、schema 和 lua 脚本，支持任意双拼方案。
    url = "https://github.com/amzxyz/rime-wanxiang/releases/download/v${finalAttrs.version}/rime-wanxiang-moqi-fuzhu.zip";
    hash = "sha256-a2qYH9MMX/52PVjtSZskv4xYG1i7cY5p4Sid8pFm8m0=";
  };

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

  # 升级本包应运行 `just up rime-wanxiang`，由 scripts/up-pkgs.sh 查询 `gh api repos/amzxyz/rime-wanxiang/releases/latest`。
  # 该脚本将 asset `rime-wanxiang-moqi-fuzhu.zip` 的 digest 转为 SRI 并写回这里的 version 和 hash。
  # 该过程只读取元数据，不下载 30 MB 的压缩包。
  # 下方的 updateScript 不被任何 recipe 调用，仅用于手动运行 `nix-update rime-wanxiang`。
  # 大模型语法包由 pkgs/by-name/rime-wanxiang-gram 单独提供，因为它的 tag 使用上游文件更新时间，与本包版本号相互独立。
  # 升级后需要人工核对 modules/desktop/input/fcitx5-rime-wanxiang.nix 中按索引编写的 `switches/@N/reset`。
  # 上游增删开关会改变这些索引位置。
  passthru.updateScript = nix-update-script {};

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
    downloadPage = "https://github.com/amzxyz/rime-wanxiang/releases";
    changelog = "https://github.com/amzxyz/rime-wanxiang/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.cc-by-40;
    maintainers = [];
    platforms = lib.platforms.all;
  };
})
