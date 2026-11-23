{
  lib,
  fetchurl,
  stdenvNoCC,
  unzip,
  nix-update-script,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "rime-wanxiang";
  version = "18.2.0";

  src = fetchurl {
    # 墨奇辅助码增强版 (Pro) 完整配置包: 含词库/schema/lua, 支持任意双拼挂载.
    url = "https://github.com/amzxyz/rime-wanxiang/releases/download/v${finalAttrs.version}/rime-wanxiang-moqi-fuzhu.zip";
    hash = "sha256-qcqJXbC/YudNiHcSTkq/eKDUs5XORXXbH4eKzP9YIY0=";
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

  # 单一 src, URL 里带 version —— nix-update 能接管: 升级 = `just up rime-wanxiang`
  # (justfile 的 update_pkg 调 nix-update --flake), 它会改这里的 version 与 hash。
  # 大模型语法包不在这里, 也不该塞回来: 它的 tag 是上游 asset 的更新时间, 跟
  # 上游版本号各走各的 (见 pkgs/by-name/rime-wanxiang-gram)。
  # 升版本之后人工再核一遍 modules/desktop/input/fcitx5-rime-wanxiang.nix 里
  # 按下标写的 switches/@N/reset: 上游增删开关就会移位。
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
