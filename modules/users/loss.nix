# User "loss" 主切面 —— 仅引跨平台/跨架构通用切面。
# 平台/host 锁定的切面在对应 host 主切面 includes 里。
# User entity 由各 host 文件在 den.hosts.<system>.<host>.users.loss 声明。
#
# 这里的切面只能写 homeManager / user 类。写 nixos.* 的切面必须 include 在宿主上:
# 用户作用域写的 host 类内容现在靠 den 的 transition default 才回流到宿主, 那条默认
# 2027-01-01 到期 (den #694), 到期后它停在 user 作用域里 —— 而 user 作用域没有 nixos
# 类, 等于静默失效。system/xdg、dev/lang/rust、hacking、virt/arion、security/sops 等混合切面
# 均挂在宿主的 includes (并由 checks.den-invariants 强制检验), 它们的 homeManager/user 半边由
# 下面的 den.batteries.host-aspects 投回给 loss。
{
  den,
  # den angle-bracket syntax needs __findFile in lexical scope.
  # deadnix is configured with no-underscore=true so it will not remove it.
  __findFile,
  ...
}: {
  den.aspects.loss = {
    includes = [
      den.provides.primary-user
      # loss 是个人主用户，显式 opt-in 接收所在 host aspect tree 中的 user classes
      # (homeManager/hjem 等)。user 自己的 includes 不依赖 host-aspects。
      den.batteries.host-aspects
      # shell 选择: 切 zsh ↔ fish 只改这个 Selection Variant；root 与 user-shell battery 由 variant 带入。
      <lossilk/cli/shell/fish>

      # HM 平台策略 (autoExpire weekly + wget)
      <lossilk/home-manager>
      # cli (XDG: Terminal=true, nixpkgs: shells/ + tools/)
      <lossilk/cli/starship> # 命令行提示符
      <lossilk/cli/atuin> # shell history
      <lossilk/cli/utils> # coreutils 替代 + 杂项
      <lossilk/cli/fzf> # 模糊搜索
      <lossilk/cli/zoxide> # 智能 cd

      # dev (nixpkgs: development/)
      <lossilk/dev/git> # Git 栈 (includes _.gh + _.lazygit)
      <lossilk/dev/git/jujutsu> # Git-compatible source-control workflow
      <lossilk/dev/extras> # 杂项开发辅助包
      <lossilk/dev/workflow/just> # Justfile 命令执行器
      <lossilk/dev/workflow/direnv> # 自动加载项目环境变量
      <lossilk/dev/workflow/devenv> # 可复制开发沙盒
      <lossilk/dev/workflow/hyperfine> # 基准测试工具
      <lossilk/dev/workflow/herdr> # 进程管理器
      <lossilk/dev/workflow/ni> # 自动检测包管理器
      <lossilk/dev/workflow/ansible> # 自动化运维
      <lossilk/dev/lang/go>
      <lossilk/dev/lang/python>
      <lossilk/dev/lang/nix>
      <lossilk/dev/lang/javascript>
      <lossilk/dev/editors/neovim> # 默认编辑器 + EDITOR/VISUAL
      <lossilk/dev/editors/helix> # Helix 模态编辑器
      <lossilk/dev/editors/zed> # Zed GUI 编辑器

      # AI 辅助工具
      # 这里只放 CLI。paseo 由有桌面的 host 显式 include (ai._.paseo-daemon 是
      # 服务, ai._.paseo 是 GUI) —— 放进 user 主切面的话,
      # den.batteries.host-aspects 会把它带到 headless VM 上。
      <lossilk/ai/pi>
      <lossilk/ai/codex> # Codex CLI (OpenAI 官方编码 agent)
      <lossilk/ai/claude-code> # Claude Code CLI (Anthropic 官方编码 agent)
      <lossilk/ai/antigravity> # Antigravity CLI (Google 官方编码 agent, 主程序 agy)

      # security / networking
      # 只取 agent 半边 (ssh-agent + GitHub over 443 经 clash 代理)。
      # server 半边是 host 级服务, 当前没有 host 引它 (原 headless VM 已移除)。
      # security/sops 是混合切面, 由宿主 include 后经 host-aspects 投回 homeManager 半边。
      <lossilk/networking/ssh/agent>
      <lossilk/security/bitwarden>
    ];

    # initialPassword 走 user class (den.provides.os-user 自动路由到 users.users.loss.*)
    user.initialPassword = "loss";
  };
}
