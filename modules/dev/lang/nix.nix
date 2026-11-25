{inputs, ...}: {
  flake-file.inputs.nix-index-database = {
    url = "github:nix-community/nix-index-database";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  flake-file.inputs.nix-alien = {
    url = "github:thiagokokada/nix-alien";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.nix-index-database.follows = "nix-index-database";
  };

  lossilk.dev._.lang._.nix.homeManager = {pkgs, ...}:
  # nix-alien 来自上游 flake, 使用自身实例化且仅含自有 overlay 的 nixpkgs,
  # 消费方的 nixpkgs.overlays 不会对其生效。
  # 因此在此将 python3 替换为下方包含 deal 修复的版本。
  #
  # deal 的 tests/test_linter/test_extractors/test_exceptions.py 在模块级调用
  # get_docstring_parser_tests(), 将 docstring_parser 包内的 tests/ 目录作为数据源。
  # docstring-parser 0.18.0 的 wheel 不包含 tests/ 目录, nixpkgs 也没有安装该目录。
  # pytest 在 collection 阶段就会抛出 FileNotFoundError, 导致整个 pytestCheckPhase 中止。
  # 这源于上游测试对分发形态的假设而非本地用法问题, 因此只跳过该测试文件。
  # 待 nixpkgs 将其加入 disabledTestPaths 或上游改为内联数据后, 即可删除这段覆盖。
  # deal 经由 icontract 和 pylddwrap 被 nix-alien 传递依赖, 并不直接安装。
  let
    python3 = pkgs.python3.override {
      packageOverrides = _pyFinal: pyPrev: {
        deal = pyPrev.deal.overridePythonAttrs (old: {
          disabledTestPaths =
            (old.disabledTestPaths or [])
            ++ ["tests/test_linter/test_extractors/test_exceptions.py"];
        });
      };
    };
  in {
    home.packages = [
      pkgs.nixd
      pkgs.nix-init
      pkgs.nix-inspect
      pkgs.nix-output-monitor
      pkgs.nix-tree
      pkgs.nix-update
      pkgs.nurl
      pkgs.statix
      (inputs.nix-alien.packages.${pkgs.stdenv.hostPlatform.system}.nix-alien.override {
        inherit python3;
      })
    ];
  };
}
