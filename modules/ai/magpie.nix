# lossilk.ai._.magpie —— magpie: 给本机每个 AI 编码 agent 挑模型用。
#
# 上游在独立仓库 yetone/magpie-releases 提供官方 flake，输出 packages.magpie 和
# packages.magpie-cli。这里直接消费该 flake，不再在 pkgs/by-name 里重打包 release
# 二进制；desktop entry 和图标由官方包安装到 share/applications 与 hicolor。
#
# `magpie app` 起桌面应用并同时当网关 (默认 127.0.0.1:3425), `magpie tui` /
# `magpie web` 走终端或浏览器。
#
# 上游的 `magpie://` 一键导入要 x-scheme-handler/magpie 有默认处理程序:
# .desktop 里声明了 MimeType, 但默认程序得有 xdg.mimeApps 条目才算数。这里没写,
# 等真要浏览器一键导入时再挂到 system/xdg 那层。
{inputs, ...}: {
  flake-file.inputs.magpie = {
    url = "github:yetone/magpie-releases";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  lossilk.ai._.magpie.homeManager = {pkgs, ...}: {
    home.packages = [
      inputs.magpie.packages.${pkgs.stdenv.hostPlatform.system}.magpie
    ];
  };
}
