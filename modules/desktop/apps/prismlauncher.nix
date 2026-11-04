# Prism Launcher: Minecraft Java 版启动器 (GUI)。
#
# GUI 应用, 纯用户会话语义: 只用 homeManager class, 装在 home.packages —— 同
# apps._.pulse / _.obsidian 的判断, 没有需要 root 的系统服务或 udev 规则。
#
# nixpkgs 的 prismlauncher 默认带 jdk25 / jdk21 / jdk17 / jdk8, 已覆盖
# NeoForge 1.21.x 要求的 Java 21, 不需要 override jdks。
#
# ── LittleSkin 外置登录 (预留, 当前未启用) ────────────────────────────────
# Prism 官方不支持 authlib-injector (上游 PR #543 "Custom Yggdrasil" 未合并),
# 要接 LittleSkin 得靠 wrapper command: mmcai_rs + 手动放 authlib-injector.jar。
# mmcai_rs 的 linux-x86_64 产物是 glibc 动态链接的预编译二进制 (interpreter
# /lib64/ld-linux-x86-64.so.2, 依赖 libssl.so.3 / libcrypto.so.3), 在 NixOS 上
# 需要 programs.nix-ld —— 本机 host 已 include system._.nix-ld, 这一条就位。
# 真要用时: Prism 的「实例设置 → 自定义命令」填 mmcai_rs, 并把
# authlib-injector.jar 放到它读得到的位置。现在不预装, 免得为一个没用上的登录
# 方式引入两个非 nixpkgs 二进制。
_: {
  lossilk.desktop._.apps._.prismlauncher.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.prismlauncher
    ];
  };
}
