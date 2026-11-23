# 万象拼音的大模型语法包 (wanxiang-lts-zh-hans.gram, 约 391 MB), 是必装组件:
# 所有版本的用户都要把它和方案文件放在一起 ($out/share/rime-data/)。
#
# 为什么不直连上游 amzxyz/rime-wanxiang-data 的滚动 tag `LTS`: 那个 release
# 原地重传, 没有版本号也没有历史, 内容一变仓库里的 hash 就烂一次 (2026-10-01、
# 2026-10-09 各中过一次), 而 nix 要等构建时把 400 MB 下完才报 mismatch。
# 2026-11-18 上游还把它从 LTS 里删过一次 (仓库同时改名 rime-wanxiang-data) ——
# 当天又传了回来, 现在 LTS 下 hans asset 在, updated_at 2026-11-18T14:05:43Z,
# digest 与下面这个快照逐字节相同; 但"删了又传回"这件事本身就说明滚动源连
# "下次还在"都不保证。
#
# 所以钉 OrdChaos/RIME-LMDG.snapshot 的快照 release: 每个 tag 是上游 asset 的
# 更新时间 (GMT+8, YYYYmmddHHMMSS), 内容永不再变, asset digest 由 GitHub 直接
# 给出 —— 核对 / 重钉都不用下载那 391 MB。代价是镜像自己也得读上游那个 asset,
# 上游真不恢复就停在这个 tag 上。
#
# 没有 updateScript: 快照 tag 不可变, 也没有"版本号"可跟; 换快照 = 手改下面的
# version 与 hash (hash 由 gh api 的 asset digest: sha256:<hex> 转 SRI, 不下载)。
# nix-update 只认带 version 的版本化源, 走不到这里。
{
  lib,
  fetchurl,
  stdenvNoCC,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "rime-wanxiang-gram";
  version = "20261118220543";

  src = fetchurl {
    url = "https://github.com/OrdChaos/RIME-LMDG.snapshot/releases/download/${finalAttrs.version}/wanxiang-lts-zh-hans.gram";
    hash = "sha256-6d3VAbfVNrxeoTRvj5AK5JpxmgW+NJ4KF8sn5xcUPKU=";
  };

  dontUnpack = true;

  installPhase = ''
    runHook preInstall

    install -Dm444 "$src" "$out/share/rime-data/wanxiang-lts-zh-hans.gram"

    runHook postInstall
  '';

  meta = {
    description = "Wanxiang Rime LTS grammar model (snapshot-pinned)";
    longDescription = ''
      万象拼音的大模型语法包 wanxiang-lts-zh-hans.gram, 取自
      OrdChaos/RIME-LMDG.snapshot 的快照 release (tag = 上游 asset 的更新时间),
      不是滚动 tag `LTS` 的当前内容。

      用户必须把它和解法文件 (pkgs/by-name/rime-wanxiang) 放进同一个
      rime-data 目录才能生效。
    '';
    homepage = "https://github.com/amzxyz/rime-wanxiang-data";
    downloadPage = "https://github.com/OrdChaos/RIME-LMDG.snapshot/releases";
    license = lib.licenses.cc-by-40;
    maintainers = [];
    platforms = lib.platforms.all;
  };
})
