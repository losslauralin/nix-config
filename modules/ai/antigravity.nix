# Antigravity CLI 是 Google 的终端编码 agent 客户端，主程序为 agy。
# 这个切面只安装 CLI，不包含同名 IDE。
_: {
  lossilk.ai._.antigravity.homeManager = {pkgs, ...}: {
    home.packages = [pkgs.antigravity-cli];
  };
}
