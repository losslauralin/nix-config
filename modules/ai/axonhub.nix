# AxonHub —— 本机 AI 网关, 以 GUI 应用形态安装 (pkgs/by-name/axonhub-desktop)。
#
# 网关就是应用内嵌的那个 server (上游 cmd/axonhub-desktop 直接 import
# internal/server), 所以: 手动启动, 只听 loopback, 关掉应用即断。别在这层加
# systemd 服务 —— 那会和应用抢同一个端口。
#
# 纯 user 侧切面: 包进 home.packages, 由 host 的 includes 引用、经 loss 的
# den.batteries.host-aspects 投影到用户 (与 ai._.eta 同形)。
#
# 客户端侧的 base URL / 凭证仍是运行时配置, 见 docs/ai-axonhub-gateway.md。
{inputs, ...}: {
  lossilk.ai._.axonhub._.local.homeManager = {pkgs, ...}: {
    home.packages = [
      # class module 拿不到 inputs, 这里的 inputs 是外层闭包 (paseo/eta 同形)
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.axonhub-desktop
    ];
  };
}
