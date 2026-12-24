# lossilk.desktop._.apps._.logseq 安装 Logseq 知识库笔记客户端。
#
# nixpkgs 提供 pkgs.logseq（当前上游为 logseq-og 1.0.0 unstable 构建），
# 仅需用户会话，因此与 apps._.prismlauncher、apps._.hmcl 一致只声明 homeManager 类。
# 笔记库目录由应用内选择，属于运行期状态，不由 Nix 管理。
{
  lossilk.desktop._.apps._.logseq = {
    homeManager = {pkgs, ...}: {
      home.packages = [
        pkgs.logseq
      ];
    };
  };
}
