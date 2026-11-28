# Codex CLI 是 OpenAI 的编码 agent 命令行工具。
# 这里只安装程序，供应商和密钥在 cc-switch 里切换。
_: {
  lossilk.ai._.codex.homeManager = {pkgs, ...}: {
    home.packages = [pkgs.codex];
  };
}
