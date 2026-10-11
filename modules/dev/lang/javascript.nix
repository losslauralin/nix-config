{
  lossilk.dev._.lang._.javascript.homeManager = {pkgs, ...}: {
    home.packages = with pkgs; [
      deno
      # 不用 fnm/nvm: 它们装的是 nodejs.org 的通用 Linux 动态链接二进制, 在 NixOS
      # 上根本起不来 (缺 /lib64/ld-linux-x86-64.so.2)。要按项目切版本就用 devenv。
      nodejs
      ni
    ];
    programs.bun.enable = true;
  };
}
