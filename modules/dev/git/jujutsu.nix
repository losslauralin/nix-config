{inputs, ...}: {
  # Upstream ships a flake.nix without a binary cache, so follow our nixpkgs
  # to avoid duplicating a nixpkgs node in flake.lock.
  flake-file.inputs.jj-hunk = {
    url = "github:laulauland/jj-hunk";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  lossilk.dev._.git._.jujutsu.homeManager = {pkgs, ...}: {
    home.shellAliases.jji = "jj --ignore-immutable";

    home.packages = [
      pkgs.difftastic
      pkgs.jjui
      # Skip integration tests until upstream PR laulauland/jj-hunk#13 lands:
      # tests/integration.rs hardcodes .parent().parent() for the binary path,
      # which breaks under Cargo 1.100.1's build directory layout.
      (inputs.jj-hunk.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs {
        doCheck = false;
      })
    ];

    programs.jujutsu = {
      enable = true;
      settings = {
        user = {
          name = "Loss";
          email = "lossilklauralin@gmail.com";
        };

        # https://isaaccorbrey.com/notes/jujutsu-megamerges-for-fun-and-profit
        revset-aliases = {
          "closest_merge(to)" = "heads(::to & merges())";
          # Exclude empty/undescribed commits, private:* commits and their descendants,
          # and mutable merges and their descendants so advancing bookmarks from a
          # megamerge errors out instead of pulling bookmarks across it.
          "closest_pushable(to)" = "heads(::to & mutable() & ~description(exact:\"\") & ~empty() & ~(description(glob:\"private:*\")::) & ~((mutable() & merges())::))";
        };
        revsets = {
          "bookmark-advance-to" = "closest_pushable(@)";
        };
        aliases = {
          stack = [
            "rebase"
            "--after"
            "trunk()"
            "--before"
            "closest_merge(@)"
            "--revision"
          ];
          stage = [
            "stack"
            "closest_merge(@)+:: ~ empty()"
          ];
          restack = [
            "rebase"
            "--onto"
            "trunk()"
            "--source"
            "roots(trunk()..) & mutable()"
            "--simplify-parents"
          ];
          tug = [
            "bookmark"
            "advance"
          ];
          # Fork 状态专用：仅用于配置了 upstream 远端的 fork 仓库（普通仓库无 upstream 会直接退出）。
          # 从 upstream 只拉取 main，再将本地定制提交重放到最新 main@upstream 之上，不自动 push。
          # 用法：`jj sync`（通过 restack 重放全部 mutable 定制/megamerge）或 `jj sync <bookmark>`（仅重放指定分支）。
          sync = [
            "util"
            "exec"
            "--"
            "sh"
            "-c"
            ''
              set -eu
              if ! jj git remote list | awk '{print $1}' | grep -qx 'upstream'; then
                echo "jj sync is for fork repos only: remote 'upstream' not found." >&2
                exit 1
              fi
              jj git fetch --remote upstream --branch main
              if [ "$#" -ge 1 ]; then
                jj rebase -s "roots(main@upstream..$1)" -d 'main@upstream' --simplify-parents
              else
                jj restack
              fi
            ''
            "jj-sync"
          ];
        };
        ui = {
          default-command = [
            "log"
            "--no-pager"
            "--reversed"
          ];
          show-cryptographic-signatures = true;
          diff-formatter = "difft";
        };
        git = {
          private-commits = "description(glob:'private:*')";
          write-change-id-header = true;
        };
      };
    };
  };
}
