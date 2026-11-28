{inputs, ...}: {
  imports = [
    inputs.treefmt-nix.flakeModule
  ];

  flake-file.inputs.treefmt-nix = {
    url = "github:numtide/treefmt-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  perSystem = {
    treefmt = {
      projectRootFile = "flake.nix";

      programs = {
        alejandra.enable = true;
        deadnix = {
          enable = true;
          # 忽略以下划线开头的参数，例如 den 使用的 __findFile。
          no-underscore = true;
        };
        statix.enable = true;

        shfmt.enable = true;
        shellcheck.enable = true;

        rustfmt.enable = true;

        black.enable = true;
        ruff-format.enable = true;
        ruff-check.enable = true;

        gofmt.enable = true;
        gofumpt.enable = true;

        biome.enable = true;

        just.enable = true;

        yamlfmt.enable = true;
        jsonfmt.enable = true;
      };

      settings = {
        on-unmatched = "warn";
        # biome 默认包含 *.json 与 *.jsonc（默认 tab 缩进），与 jsonfmt（2 空格）冲突。
        # 将 JSON 排除出 biome，由 jsonfmt 独占 *.json 格式化。
        formatter.biome.excludes = [
          "*.json"
          "*.jsonc"
        ];
        excludes = [
          "*.md"
          "LICENSE"
          # 引入的第三方 skill，例如 Anthropic 的 skill-creator，属于上游产物，不是本仓库源码。
          # 对它们运行 ruff 或 deadnix 会改写外部代码，并破坏 skills-lock.json 为可复现重装记录的内容哈希。
          # 排除 *.md 和 LICENSE 也是出于同样原因。
          ".agents/skills/**"
          ".pi-dev-output/**"
          ".ralph/**"
          "secrets/**"
          "**/facter.json"
        ];
      };
    };
  };
}
