# nix-ld —— 通用 Linux ELF 的运行垫片。
#
# NixOS 在 /lib64/ld-linux-x86-64.so.2 放的是 stub-ld: 一个只负责打印
# "NixOS cannot run dynamically linked executables ..." 就退出的桩。所以从网上
# 抓来的预编译二进制 —— npm/bun 全局装的 CLI、解压出来的 tar 包、AppImage 里那层
# —— 一律起不来, 报的就是那句话。打开这个开关即把桩换成真的链接器。
#
# 代价: 这些二进制没有构建来源, 库在运行时按名字解析, 不受 nixpkgs 版本钉住 ——
# store 里的库一升级它们可能就断, 而且没有 rebuild 跟着走。Nix 自己构建的软件
# 不受影响, 它们照旧走 store 里的解释器; 这里只在没人给路径的时候接手。
{lossilk, ...}: {
  lossilk.system._.nix-ld.nixos.programs.nix-ld.enable = true;
}
