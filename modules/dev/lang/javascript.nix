{
  lossilk.dev._.lang._.javascript.homeManager = {pkgs, ...}: {
    home.packages = with pkgs; [
      deno
      # 不使用 fnm 和 nvm, 因为它们安装的是 nodejs.org 的通用 Linux 动态链接二进制,
      # 在 NixOS 上因缺少 /lib64/ld-linux-x86-64.so.2 而无法运行。
      # 需要按项目切换版本时使用 devenv。
      nodejs
      ni
    ];
    programs.bun.enable = true;
  };
}
