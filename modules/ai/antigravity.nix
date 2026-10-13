# Antigravity CLI — Google 的终端编码 agent 客户端。
# nixpkgs 属性名是 antigravity-cli, 主程序为 agy (CLI 形态; 同名 IDE 不在这里)。
_: {
  lossilk.ai._.antigravity.homeManager = {pkgs, ...}: {
    home.packages = [pkgs.antigravity-cli];
  };
}
