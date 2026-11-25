# HMCL 即 Hello Minecraft! Launcher，是一款 Minecraft Java 版启动器。
#
# 该启动器属于纯用户会话的 GUI 应用，因此仅使用 homeManager 类并安装到 home.packages。
# 本切面不包含 nixos 模块，因为 HMCL 自行管理游戏实例、Java 运行时和 authlib-injector，不需要 root 权限的系统服务或 udev 规则。
# nixpkgs 的 hmcl 包已在 `runtimeDeps` 中通过 LD_LIBRARY_PATH 提供 LWJGL 所需的 glfw3-minecraft、openal、libGL 和 vulkan-loader，PATH 中也包含 xrandr。
# 与 apps._.pulse 的处理一致，主机上无需额外启用 gaming 切面。
#
# 本机保留 apps._.prismlauncher 作为常规启动器，同时安装 HMCL 以支持 LittleSkin 外置登录。
# 目标服务器运行 Enigmatica 10，采用 MC 1.21.1 和 NeoForge，并使用基于 authlib-injector 和 Yggdrasil 协议的 LittleSkin 外置登录。
# PrismLauncher 上游未合并 PR #543 "Custom Yggdrasil"，且官方明确表示不会实现 authlib-injector。
# 在 PrismLauncher 中使用外置登录必须将 mmcai_rs 设为 wrapper command 并手动放置 authlib-injector.jar。
# mmcai_rs 官方的 linux-x86_64 预编译二进制使用 glibc 动态链接，解释器为 /lib64/ld-linux-x86-64.so.2，并依赖 libssl.so.3 和 libcrypto.so.3。
# 本机实测直接运行该二进制会报错 "Could not start dynamically linked executable"，需要主机启用系统级的 programs.nix-ld，该配置现已包含在 apps._.prismlauncher 中。
# HMCL 内置添加认证服务器功能以支持外置登录，直接填写 https://littleskin.cn/api/yggdrasil 即可，无需额外二进制文件。
#
# nixpkgs 中的 hmcl 默认设置 `minecraftJdks = [ hmclJdk jdk25 ]`，其中 `hmclJdk = jdk.override { enableJavaFX = true; }`。
# nixpkgs 默认的 `jdk` 为 Java 21，正好符合 NeoForge 21.1 要求的主版本，因此无需覆盖 minecraftJdks。
# 如果 HMCL 仍提示缺少 Java 并尝试下载通用 glibc 构建的 JRE，那些构建在 NixOS 上同样需要 nix-ld 才能运行，因此应优先在实例设置中手动选择系统的 Java 21。
#
# 在 Wayland 下，HMCL 的 "使用系统 GLFW" 开关位于应用高级设置中，属于应用内状态而非声明式配置，因此不在此处设置。
# 所需的 glfw3-minecraft 已包含在软件包的 `runtimeDeps` 中。
_: {
  lossilk.desktop._.apps._.hmcl.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.hmcl
    ];
  };
}
