# lossilk.ai._.magpie —— magpie: 给本机每个 AI 编码 agent 挑模型用。
#
# 本地包 (pkgs/by-name/magpie), nixpkgs 里没有。`magpie app` 起桌面应用并同时
# 当网关 (默认 127.0.0.1:3425), `magpie tui` / `magpie web` 走终端或浏览器。
# desktop entry 和图标由包自己装到 share/applications 与 hicolor, 这里不重复写。
#
# 上游 release 里那个二进制会自更新, 但从 0.1.2946 起它认 Nix store 并拒绝覆盖自己 ——
# 本地包因此直接重打包上游预编译二进制, 版本与 hash 记在 source.json,
# 理由写在 pkgs/by-name/magpie/package.nix 开头。这里只是把它挂进 home.packages。
#
# 上游的 `magpie://` 一键导入要 x-scheme-handler/magpie 有默认处理程序:
# .desktop 里声明了 MimeType, 但默认程序得有 xdg.mimeApps 条目才算数。这里没写,
# 等真要浏览器一键导入时再挂到 system/xdg 那层。
{inputs, ...}: {
  lossilk.ai._.magpie.homeManager = {pkgs, ...}: {
    home.packages = [
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.magpie
    ];
  };
}
