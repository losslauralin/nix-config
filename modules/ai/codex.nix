# Codex CLI 是 OpenAI 的编码 agent 命令行工具。
# 这里只安装程序。网关地址和密钥属于运行时配置，见 docs/ai-axonhub-gateway.md。
_: {
  lossilk.ai._.codex.homeManager = {pkgs, ...}: {
    home.packages = [pkgs.codex];
  };
}
