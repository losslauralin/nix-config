# wanxiang-lts-zh-hans.gram 是万象拼音的大模型语法包，体积约 391 MB。
# 所有版本的用户都必须将它与方案文件放在同一目录 $out/share/rime-data/ 中。
#
# 本包不直接拉取上游 amzxyz/rime-wanxiang-data 的滚动 tag `LTS`。
# 该 release 会原地覆盖文件，既没有版本号也没有历史记录，内容更新后仓库中的 hash 就会失效。
# 2026-10-01 和 2026-10-09 均发生过 hash 失效，Nix 要在构建时下载完约 400 MB 文件后才报 mismatch。
# 2026-11-18 上游将仓库改名为 rime-wanxiang-data 时，曾从 LTS 中删除该文件并在当天重新上传。
# 当前 LTS 中该文件的 updated_at 为 2026-11-18T14:05:43Z，digest 与下方快照逐字节一致。
# 但此次删除说明滚动源不保证文件持续存在。
#
# 因此本包固定使用 OrdChaos/RIME-LMDG.snapshot 的快照 release。
# 每个 tag 为上游文件的 GMT+8 更新时间，格式为 YYYYmmddHHMMSS，发布后内容不再变动。
# GitHub 会直接提供 asset digest，核对和更新固定版本都无需下载这 391 MB 文件。
# 代价是该镜像同样依赖上游文件，如果上游永久下架，本包会停留在当前 tag。
#
# 本包不提供 updateScript，因为快照 tag 没有常规版本号，nix-update 只支持版本化源。
# 更换快照时需要手动修改下面的 version 和 hash。
# 可通过 gh api 获取 `sha256:<hex>` 格式的 asset digest 并转为 SRI，无需下载文件。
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
