{
  lib,
  fetchurl,
  stdenvNoCC,
  unzip,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "rime-wanxiang";
  version = "18.1.12";

  srcs = [
    (fetchurl {
      # 墨奇辅助码增强版 (Pro) 完整配置包: 含词库/schema/lua, 支持任意双拼挂载.
      url = "https://github.com/amzxyz/rime-wanxiang/releases/download/v${finalAttrs.version}/rime-wanxiang-moqi-fuzhu.zip";
      hash = "sha256-HrntcW/pq1QUj0fhV2VZnr9VuzkqsjPYWpl7hJ9FZAs=";
    })
    (fetchurl {
      # 大模型语法包 (必装组件): 所有版本用户均必须下载, 与方案文件放一起.
      # 上游只有 tool / dict-nightly / LTS 三个滚动 tag, 没有版本化 release, 这个
      # asset 会被原地重传, hash 定期失效 (2026-10-01, 2026-10-09 各中过一次)。
      # 重钉不用再下那近 400 MB: GitHub 的 asset API 直接给 sha256 digest, 转成 SRI
      # 后与构建报出的 got 对一下就行; 文件本身进不了 git。
      url = "https://github.com/amzxyz/RIME-LMDG/releases/download/LTS/wanxiang-lts-zh-hans.gram";
      hash = "sha256-ZRKIPE7AwgFb7sqQcV1NzXQ2ctg1iAxp6YGKaIYJuhk=";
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
  # nix-update 只读 `pkg.src`。本包是 `srcs` 两源、其中一个是原地重传的滚动 asset，
  # 那条路既走不到也更新不了任何东西 —— 挂着只会让人以为这里有自动化。

  meta = {
    description = "Wanxiang Rime data (Moqi auxiliary codes) with LTS grammar model";
    longDescription = ''
      万象拼音 Pro (墨奇辅助码) 完整配置包, 直接来自上游 GitHub release:
      rime-wanxiang-moqi-fuzhu.zip, 加上 RIME-LMDG LTS release 的
      wanxiang-lts-zh-hans.gram 大模型语法包 (nixpkgs 不打包此文件).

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
