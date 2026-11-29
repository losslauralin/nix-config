# 用户 loss 的主切面仅引入跨平台且跨架构的通用切面。
# 与具体平台或主机绑定的切面在对应主机的 includes 中引入。
# 用户实体由各主机文件在 den.hosts.<system>.<host>.users.loss 中声明。
#
# 此处引入的切面只能包含 homeManager 和 user 类。包含 nixos 配置的切面必须在宿主上引入。
# 用户作用域中声明的 host 类配置目前依赖 den 的过渡期默认行为才能传播到宿主。
# 该过渡行为记录在 den #694 中，将于 2027-01-01 到期。
# 到期后此类配置会留在 user 作用域中，而 user 作用域不包含 nixos 类，会导致配置静默失效。
# system/xdg、dev/lang/rust、hacking、virt/arion、security/sops 等混合切面均由宿主的 includes 引入，
# 并由 checks.den-invariants 强制校验。
# 它们的 homeManager 和 user 部分通过下方的 den.batteries.host-aspects 投影给 loss。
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
      # loss 作为主用户显式启用 host-aspects，接收所在宿主切面树中的 homeManager 和 hjem 等用户类模块。
      den.batteries.host-aspects
      # 切换 zsh 和 fish 只需修改此 Selection Variant，root 与 user-shell battery 会随之引入。
      <lossilk/cli/shell/fish>

      # Home Manager 平台策略，配置每周自动清理和 wget。
      <lossilk/home-manager>
      <lossilk/cli/starship>
      <lossilk/cli/atuin>
      <lossilk/cli/utils>
      <lossilk/cli/fzf>
      <lossilk/cli/zoxide>

      <lossilk/dev/git>
      <lossilk/dev/git/jujutsu>
      <lossilk/dev/extras>
      <lossilk/dev/workflow/just>
      <lossilk/dev/workflow/direnv>
      <lossilk/dev/workflow/devenv>
      <lossilk/dev/workflow/hyperfine>
      <lossilk/dev/workflow/herdr>
      <lossilk/dev/workflow/ni>
      <lossilk/dev/workflow/ansible>
      <lossilk/dev/lang/go>
      <lossilk/dev/lang/python>
      <lossilk/dev/lang/nix>
      <lossilk/dev/lang/javascript>
      <lossilk/dev/editors/neovim>
      <lossilk/dev/editors/helix>
      <lossilk/dev/editors/zed>

      # 此处仅引入 AI 命令行工具。
      # 需要 systemd 服务或桌面会话的 AI 切面（ai._.paseo-daemon、ai._.paseo、ai._.eta）由带桌面的宿主显式引入，避免通过 host-aspects 带入无头虚拟机。
      <lossilk/ai/pi>
      <lossilk/ai/codex>
      <lossilk/ai/claude-code>
      <lossilk/ai/antigravity>

      # 仅引入 ssh-agent 与经 clash 代理通过 443 端口访问 GitHub 的客户端配置。
      # SSH 服务端属于宿主级配置，当前没有宿主引入。
      # security/sops 为混合切面，由宿主引入后经 host-aspects 投影其 homeManager 部分。
      <lossilk/networking/ssh/agent>
      <lossilk/security/bitwarden>
    ];

    # initialPassword 属于 user 类，由 den.provides.os-user 自动路由到 users.users.loss。
    user.initialPassword = "loss";
  };
}
