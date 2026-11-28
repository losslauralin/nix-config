# CC Switch 用来在 Claude Code、Codex 等工具之间切换 API 供应商，这里安装
# pkgs/by-name/cc-switch 重打包的桌面端。
#
# 缩放和 GTK 后端交给合成器会话，这里不设置 GDK_* 或 WEBKIT_* 环境变量：白屏一类的
# GPU 故障属于主机事实，在主机规格里处理。
#
# 上游内置自更新会尝试用 pkexec 安装 .deb，在 NixOS 上用不了：运行后在应用设置里关闭
# 自动更新，升级走 `just up cc-switch`。
{inputs, ...}: {
  lossilk.ai._.cc-switch._.local.homeManager = {pkgs, ...}: {
    home.packages = [
      # class module 不接收 inputs，这里的 inputs 来自外层闭包，与 eta 一致。
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.cc-switch
    ];
  };
}
