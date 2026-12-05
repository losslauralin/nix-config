{
  lossilk.dev._.lang._.javascript.homeManager = {pkgs, ...}: {
    home.packages = with pkgs; [
      deno
      # 不使用 fnm 和 nvm, 因为它们安装的是 nodejs.org 的通用 Linux 动态链接二进制,
      # 在 NixOS 上因缺少 /lib64/ld-linux-x86-64.so.2 而无法运行。
      # 需要按项目切换版本时使用 devenv。
      nodejs
      ni
      # Paseo plugin build steps spawn `pnpm` directly, and the Paseo daemon runs as a
      # systemd service whose PATH includes this profile. Keep it here instead of an
      # imperative `nix profile install`, so plugin installs survive a rebuild.
      pnpm
    ];
    programs.bun.enable = true;
  };
}
