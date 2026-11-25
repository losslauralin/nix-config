# AxonHub 是本机 AI 网关，这里安装 GUI 桌面端 pkgs/by-name/axonhub-desktop。
#
# 上游 cmd/axonhub-desktop 直接 import internal/server，网关服务内嵌在桌面应用中。
# 应用由用户手动启动，只监听 loopback，关闭应用后服务随即停止。
# 不要在这里额外添加 systemd 服务，否则会与应用占用同一个端口。
#
# 这个切面只定义 homeManager 配置，由 host 的 includes 引入，再经 loss 的
# den.batteries.host-aspects 投影到用户，做法与 ai._.eta 相同。
#
# 客户端的 base URL 和凭证属于运行时配置，见 docs/ai-axonhub-gateway.md。
{inputs, ...}: {
  lossilk.ai._.axonhub._.local.homeManager = {pkgs, ...}: {
    home.packages = [
      # class module 不接收 inputs，这里的 inputs 来自外层闭包，与 paseo 和 eta 一致。
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.axonhub-desktop
    ];
  };
}
