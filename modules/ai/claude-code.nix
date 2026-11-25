# Claude Code CLI 是 Anthropic 的编码 agent 命令行工具，主程序为 claude。
# 网关地址和密钥属于运行时配置，见 docs/ai-axonhub-gateway.md。
_: {
  lossilk.ai._.claude-code.homeManager = {pkgs, ...}: {
    home.packages = [pkgs.claude-code];

    # 工具专属别名放在各自的切面中，与 zoxide 的 zi 和 jujutsu 的 jji 一致。
    # cli/shell 基础切面只放通用命令替代品。
    home.shellAliases.ccb = "claude --dangerously-skip-permissions";
  };
}
