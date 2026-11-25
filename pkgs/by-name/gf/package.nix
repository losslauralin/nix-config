# gf 是 tomnomnom 编写的 grep 包装器，用于 modules/hacking/default.nix 中的工具集。
#
# rev 固定在 2020-06-18 是因为上游默认分支停留在这一天。
# master 的 HEAD 仍为 dcd4c361，2024 年的 pushed_at 更新来自其他 ref，仓库有 0 个 tag 和 0 个 release。
# 由于仓库没有任何 tag，nix-update 无法自动检测版本，不能接入 updateScript，只能手动修改 rev 和 hash。
#
# 不要用 nixpkgs 中的 pkgs.gf 替代本包，nixpkgs 的 pkgs.gf 是 GDB 前端 nakst/gf，只是同名。
# nixpkgs 没有收录 tomnomnom/gf，因此保留此本地包。
#
# 上游仓库缺少 go.mod，postPatch 在构建前初始化模块文件，且项目没有第三方依赖，因此 vendorHash 为 null。
# 上游提供 gf-completion.bash、gf-completion.fish 和 gf-completion.zsh 三份补全脚本，postInstall 按标准目录安装。
{
  fetchFromGitHub,
  lib,
  buildGoModule,
}:
buildGoModule {
  pname = "gf";
  version = "unstable-2020-06-18";

  src = fetchFromGitHub {
    owner = "tomnomnom";
    repo = "gf";
    rev = "dcd4c361f9f5ba302294ed38b8ce278e8ba69006";
    hash = "sha256-deG0yNpSKxdXQEjdyMYNbNiA+z7CK3FRmEgkvUoF7p4=";
  };

  vendorHash = null;

  postPatch = ''
    go mod init github.com/tomnomnom/gf
  '';

  ldflags = [
    "-s"
    "-w"
  ];

  postInstall = ''
    install -Dm444 gf-completion.bash $out/share/bash-completion/completions/gf
    install -Dm444 gf-completion.fish $out/share/fish/vendor_completions.d/gf.fish
    install -Dm444 gf-completion.zsh $out/share/zsh/site-functions/_gf
  '';

  meta = {
    description = "Wrapper around grep to avoid typing common patterns";
    homepage = "https://github.com/tomnomnom/gf";
    license = lib.licenses.mit;
    maintainers = [];
    mainProgram = "gf";
  };
}
