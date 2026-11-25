# Prism Launcher 是 Minecraft Java 版的图形界面启动器。
#
# 该应用仅运行在用户会话中，不需要 root 权限的系统服务或 udev 规则。
# 与 apps._.pulse 和 apps._.obsidian 一致，本模块只声明 homeManager class，并通过 home.packages 安装。
#
# nixpkgs 的 prismlauncher 默认包含 jdk25、jdk21、jdk17 和 jdk8。
# 这些版本已满足 NeoForge 1.21.x 要求的 Java 21，不需要覆盖 jdks。
#
# LittleSkin 外置登录目前仅作预留，尚未启用。
# Prism 官方不支持 authlib-injector，上游 PR #543 "Custom Yggdrasil" 尚未合并。
# 接入 LittleSkin 需要通过 wrapper command 使用 mmcai_rs，并手动放置 authlib-injector.jar。
# mmcai_rs 的 linux-x86_64 产物是动态链接 glibc 的预编译二进制文件，
# 解释器为 /lib64/ld-linux-x86-64.so.2，依赖 libssl.so.3 和 libcrypto.so.3。
# 该二进制在 NixOS 上运行需要 programs.nix-ld，本机 host 已包含 system._.nix-ld，已满足该依赖。
# 启用时需要在 Prism 的实例设置中打开自定义命令，填写 mmcai_rs，
# 并将 authlib-injector.jar 放到 mmcai_rs 可读取的路径。
# 当前不预装这两个工具，避免为未启用的登录方式引入两个非 nixpkgs 二进制文件。
_: {
  lossilk.desktop._.apps._.prismlauncher.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.prismlauncher
    ];
  };
}
