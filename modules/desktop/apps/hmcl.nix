# lossilk.desktop._.apps._.hmcl —— HMCL (Hello Minecraft! Launcher): Minecraft Java 版启动器。
#
# GUI 应用, 纯用户会话语义: 只用 homeManager class, 装在 home.packages。
# 不写 nixos 半边 —— HMCL 自己管理游戏实例、Java 运行时和 authlib-injector,
# 没有需要 root 的系统服务或 udev 规则。LWJGL 需要的 glfw3-minecraft、openal、
# libGL、vulkan-loader, 以及 xrandr(1), 都已经由 nixpkgs 包的 wrapper 写进
# LD_LIBRARY_PATH / PATH (见 pkgs/by-name/hm/hmcl/package.nix 的 runtimeDeps),
# 所以不需要在 host 上另开 gaming 切面 (与 apps._.bottles 同一个判断)。
#
# 为什么是 HMCL 而不是 PrismLauncher:
# 目标服务器 (Enigmatica 10, MC 1.21.1 + NeoForge) 用 LittleSkin 做外置登录
# (authlib-injector / Yggdrasil 协议)。PrismLauncher 官方明确表示不会实现
# authlib-injector (上游 PR #543 "Custom Yggdrasil" 未合并), 只能用 mmcai_rs
# 当 wrapper command, 再手动放 authlib-injector.jar —— 而 mmcai_rs 的官方
# linux-x86_64 产物是 glibc 动态链接的预编译二进制 (interpreter
# /lib64/ld-linux-x86-64.so.2, 还依赖 libssl.so.3 / libcrypto.so.3), 在这台机器上
# 实测报 "Could not start dynamically linked executable", 必须额外打开
# system 级的 programs.nix-ld。HMCL 自带 "添加认证服务器 (外置登录)",
# 直接填 https://littleskin.cn/api/yggdrasil 就行, 零额外二进制、零 nix-ld。
#
# Java: nixpkgs 的 hmcl 默认 minecraftJdks = [ hmclJdk jdk25 ], 其中
# hmclJdk = jdk.override { enableJavaFX = true } 且 jdk = jdk21 —— 也就是
# Java 21 已经在 wrapper 的 PATH 里, 正好是 NeoForge 21.1 要求的大版本,
# 因此不需要 override minecraftJdks。
# 若 HMCL 仍提示缺 Java 并想自己下载 JRE: 那些是通用 glibc 构建, 在 NixOS 上
# 同样需要 nix-ld 才能跑, 所以优先在实例设置里手选系统 Java 21。
#
# Wayland: 本机是 Wayland-only (Umbriel)。HMCL 的 "使用系统 GLFW" 开关在
# 高级设置里, 属于应用内状态而不是声明式选项, 这里不写 —— 包 wrapper 已经把
# glfw3-minecraft 放进 LD_LIBRARY_PATH。
_: {
  lossilk.desktop._.apps._.hmcl.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.hmcl
    ];
  };
}
