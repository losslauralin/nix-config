# nix-ld 为通用 Linux ELF 二进制提供动态链接兼容层。
#
# NixOS 默认在 /lib64/ld-linux-x86-64.so.2 放置 stub-ld。该占位程序仅打印
# "NixOS cannot run dynamically linked executables ..." 后即退出。
# 因此外部下载的预编译二进制文件，例如通过 npm 或 bun 全局安装的 CLI、解压的 tar 包
# 以及 AppImage 内部可执行文件，都会因此无法运行并报上述错误。
# 启用 programs.nix-ld 后，系统会将该占位程序替换为可用的动态链接器。
#
# 该方案存在维护风险。这类二进制文件缺乏 Nix 构建来源，运行时仅按名称解析共享库，
# 不受 nixpkgs 版本约束。一旦 /nix/store 中的共享库升级，它们可能失效，且不会随系统重建自动修复。
# 由 Nix 构建的软件不受此设置影响，仍直接使用 /nix/store 中的解释器。
# nix-ld 仅在程序未指定具体解释器路径时生效。
_: {
  lossilk.system._.nix-ld.nixos.programs.nix-ld.enable = true;
}
