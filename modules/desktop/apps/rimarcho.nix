# lossilk.desktop._.apps._.rimarcho 安装 RimArcho（RimWorld 启动器与 Mod 管理器）。
#
# 上游提供自己的 flake（github:ToumanLin/RimArcho），输出 rimarcho（GTK 窗口）与 archo（TUI/CLI/MCP）。
# 该 flake 不包含 Archo Monitor（它在 Windows 上用 .NET SDK 构建），按上游安装说明需用
# RIMARCHO_MONITOR 指向 Monitor 目录（该目录直接包含 About/About.xml 与 1.5/1.6/1.7 的
# Assemblies/ArchoMonitor.dll，即发行包里的 monitor/ArchoMonitor，见 internal/app/monitor.go）。
# 这里从上游 release 发行包提取该目录到 Nix store，不依赖本地工作区目录。
{inputs, ...}: {
  flake-file.inputs.rimarcho = {
    url = "github:ToumanLin/RimArcho";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  lossilk.desktop._.apps._.rimarcho.homeManager = {pkgs, ...}: let
    # 与 flake.lock 中 rimarcho 的版本保持一致；升级 rimarcho input 时一并更新这里。
    monitorVersion = "1.2.1";
    monitorTarball = pkgs.fetchurl {
      url = "https://github.com/ToumanLin/RimArcho/releases/download/v${monitorVersion}/archo-${monitorVersion}-linux-amd64.tar.gz";
      hash = "sha256-aEyeX6ZtnZJMmoEN5MdsVj0PRNpOoraSA2CyrRQDQ80=";
    };
    monitor = pkgs.runCommandLocal "rimarcho-monitor-${monitorVersion}" {} ''
      mkdir -p $out
      tar -xzf ${monitorTarball} -C $out --strip-components=2 --no-same-owner \
        monitor/ArchoMonitor
      test -f $out/About/About.xml
      test -f $out/1.5/Assemblies/ArchoMonitor.dll
      test -f $out/1.6/Assemblies/ArchoMonitor.dll
      test -f $out/1.7/Assemblies/ArchoMonitor.dll
    '';
  in {
    home.packages = [
      inputs.rimarcho.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];

    home.sessionVariables.RIMARCHO_MONITOR = "${monitor}";
  };
}
