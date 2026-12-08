# huacnlee/cargo = stock cargo 的 drop-in 分支，把每个 worktree 的构建产物收敛到
# {CARGO_HOME}/targets/<workspace-path-hash>，并由它自己控制总大小上限，不需要再手工 cargo clean。
# 它只替换 cargo 本体，rustc 以及 rustfmt / clippy 等组件仍来自 rust-overlay 的 stable 链，
# 因此这里只打包上游 release 的单个 ELF，不做源码构建。
#
# 不要打包上游 install.sh 的 guard 和自更新：
#   * install.sh 的设计前提是"接管 rustup 代理"，它把 fork 拷成 $CARGO_HOME/bin/cargo、
#     把原代理改名 cargo.rustup，再装一个 systemd user unit 监视 $CARGO_HOME/bin/cargo，
#     被 rustup 更新覆盖时把 fork 写回去。Nix 的 PATH 由 profile 生成，$CARGO_HOME/bin 不在
#     声明式安装链路上，装 guard 只会和 Nix 抢同一个路径。
#   * 自更新要把新版本写进 $out，Nix store 只读，必然失败。
# 版本因此只能走仓库的 `just up cargo-fork`（scripts/up-pkgs.py）更新 source.json。
#
# 上游资产只发布 x86_64 / aarch64 两种平台的预编译产物，压缩包里只有一个平铺的 cargo 成员。
{
  lib,
  stdenv,
  callPackage,
  autoPatchelfHook,
  zlib,
}: let
  rel = callPackage ../../lib/fetchGitHubRelease.nix {} ./source.json;
in
  stdenv.mkDerivation {
    pname = "cargo-fork";
    inherit (rel) version src;

    # 压缩包是平铺的单文件，没有顶层目录；不显式指定时 stdenv 会尝试 cd 进一个不存在的目录。
    sourceRoot = ".";

    nativeBuildInputs = [autoPatchelfHook];

    # ldd 实测 NEEDED 只有 libz.so.1，libgcc_s.so.1（gcc 的 lib 输出）以及 libc / libm 来自
    # glibc 与 GCC 运行时。glibc 由 stdenv 默认带进来，libgcc_s 必须显式列出，
    # 否则 autoPatchelfHook 会报 "dependency libgcc_s.so.1 could not be satisfied"。
    buildInputs = [
      zlib
      stdenv.cc.cc.lib
    ];

    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 cargo $out/bin/cargo
      runHook postInstall
    '';

    # 上游 --version 输出形如
    #   cargo 1.102.0 (b5c018a28 2026-12-01) (huacnlee/cargo 0.103.0-2, https://huacnlee.github.io/cargo/)
    # 用其中的 huacnlee/cargo 断言装的确实是 fork，否则 rust-overlay 链条里的 stock cargo
    # 也能通过构建，替换会静默失效。
    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      $out/bin/cargo --version | grep -q 'huacnlee/cargo'
      runHook postInstallCheck
    '';

    meta = {
      description = "Cargo fork that centralizes build artifacts in CARGO_HOME/targets";
      longDescription = ''
        huacnlee/cargo 是 stock cargo 的 drop-in 分支: 所有 worktree 的构建产物都收敛到
        {CARGO_HOME}/targets/<workspace-path-hash>, 由 cargo 自己维护总大小上限,
        无需 cargo clean。它同时忽略 --target-dir、CARGO_TARGET_DIR、build.target-dir
        与 build.build-dir, 始终使用上面那个目录。
      '';
      homepage = "https://github.com/huacnlee/cargo";
      inherit (rel) downloadPage changelog;
      license = lib.licenses.asl20;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      mainProgram = "cargo";
      platforms = ["x86_64-linux"];
    };
  }
