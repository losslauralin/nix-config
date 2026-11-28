# 从包目录同级的 source.json 读取 GitHub Release 元数据，生成 fetchurl 所需的 src 及配套属性。
# 位于 pkgs/lib/ 而非 pkgs/by-name/，不暴露为 flake package。
# URL 路径段中的 `+` 和空格会被编码，避免 PiliPlus 等带 `+<构建号>` 的文件名请求 404。
{
  lib,
  fetchurl,
}: path: let
  info = lib.importJSON path;
  encodedAsset = lib.replaceStrings ["+" " "] ["%2B" "%20"] info.asset;
in {
  inherit (info) version tag repo asset hash;

  src = fetchurl {
    url = "https://github.com/${info.repo}/releases/download/${info.tag}/${encodedAsset}";
    inherit (info) hash;
  };

  downloadPage = "https://github.com/${info.repo}/releases";
  changelog = "https://github.com/${info.repo}/releases/tag/${info.tag}";
}
