# gf —— tomnomnom 的 grep 包装器 (modules/hacking/default.nix 里那组工具之一)。
#
# rev 钉死在 2020-06-18 不是没维护, 是上游就停在那天: master 的 HEAD 至今还是
# dcd4c361 (2024 年那次 `pushed_at` 更新来自别的 ref, 默认分支没动), 0 个 tag、
# 0 个 release。所以只能手改 rev + hash, 也接不了 updateScript —— nix-update 靠
# tag 找版本, 这里一个 tag 都没有。
#
# 别拿 nixpkgs 的 `pkgs.gf` 跟它换: 那是 nakst/gf, 一个 GDB 前端, 同名不同物。
# nixpkgs 里没有这个 gf, 这个包删不掉。
#
# 上游连 go.mod 都没有, 所以 postPatch 里现造一个, vendorHash 才是 null (无依赖);
# 三份补全在上游是真实文件 (gf-completion.{bash,fish,zsh}), 直接按发行版惯例装。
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
