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
  # nix-alien 来自上游 flake, 它用自己实例化的 nixpkgs (只带它自己的 overlay),
  # 消费方的 nixpkgs.overlays 进不去。所以在这里把 python3 换成我们这份, 只为了
  # 带上下面的 deal 修复。
  #
  # 为什么要修 deal: tests/test_linter/test_extractors/test_exceptions.py 在
  # 模块级调用 get_docstring_parser_tests(), 把 docstring_parser 包内的 tests/
  # 目录当数据源; 而 docstring-parser 0.18.0 的 wheel 不带 tests/, nixpkgs 也
  # 不装。pytest 在 collection 阶段就 FileNotFoundError, 整个 pytestCheckPhase
  # 中止。这是上游测试对分发形态的假设, 不是我们的用法问题, 所以只跳过那个
  # 文件; nixpkgs 把它加进 disabledTestPaths、或上游改成内联数据后, 这段就删。
  # deal 经 icontract → pylddwrap 被 nix-alien 传递依赖, 并不直接安装。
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
