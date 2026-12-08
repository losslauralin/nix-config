{inputs, ...}: {
  flake-file.inputs.rust-overlay = {
    url = "github:oxalica/rust-overlay";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  lossilk.dev._.lang._.rust = {
    nixos = {
      nixpkgs.overlays = [
        inputs.rust-overlay.overlays.default
      ];
    };

    homeManager = {pkgs, ...}: {
      # rustc、rustfmt、clippy、rust-analyzer 等组件仍然全部来自 rust-overlay 的
      # stable 链 pkgs.rust-bin.stable.latest.default，本仓库不替换工具链本身。
      # 只有 cargo 命令行被 pkgs.local.cargo-fork 顶掉，见下方 hiPrio。
      home.packages = [
        pkgs.rust-bin.stable.latest.default

        # pkgs.local.cargo-fork 是 huacnlee/cargo 的 drop-in 包，把每个 worktree 的构建产物
        # 收敛到 $CARGO_HOME/targets/<workspace-path-hash>，不再散落在各个仓库的 ./target。
        #
        # 用 lib.hiPrio（meta.priority = -10）而不是 home.sessionPath 前置目录：
        # home.packages 里的所有包最终都由同一个 pkgs.buildEnv 合并成 home-manager-path，
        # buildEnv 遇到同名 bin/cargo 时按 meta.priority 裁决（数字小者胜），
        # 因此 hiPrio 就在声明式安装这一层决定覆盖关系，不额外起一个 symlink farm，
        # 也不会给交互式 shell 的 PATH 手工插入条目。
        # 代价是覆盖发生在 buildEnv 内部，`which -a cargo` 只会看到 home-manager-path/bin/cargo，
        # 具体指向哪个包要 readlink 才看得出来。
        #
        # 不要设置 CARGO_TARGET_DIR：fork 的二进制内固定输出
        # "ignoring the configured target directory (--target-dir, CARGO_TARGET_DIR, build.target-dir);
        # this cargo always uses ./target" 和 "ignoring the configured build directory (build.build-dir);
        # this cargo always uses ~/.cargo/targets"，设了也只会造成误解。
        #
        # 也不要与 modules/system/xdg.nix 里的 CARGO_HOME 混淆：该处仍然把 CARGO_HOME 指到
        # $XDG_DATA_HOME/cargo，fork 的收敛目录随之变成 $XDG_DATA_HOME/cargo/targets，
        # 两者是同一份配置的两个层次，不存在冲突，不要为此挪动 CARGO_HOME。
        (pkgs.lib.hiPrio pkgs.local.cargo-fork)
      ];
    };
  };
}
