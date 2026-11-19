# flake.nix 是这个文件生成的产物 —— 不要手改它, 改这里, 再跑 nix run .#write-flake。
# 生成器只序列化 attrset, 产物里留不下任何注释; 原先写在 flake.nix 里的 why 注释
# 因此全部搬到这里, 紧挨着它解释的那一行。
{inputs, ...}: {
  imports = [
    inputs.flake-file.flakeModules.default
  ];

  flake-file.description = "A personal Nix configuration for NixOS and Home Manager.";

  # 生成出来的 outputs 函数。dendritic 展开就是
  #   inputs: inputs.flake-parts.lib.mkFlake {inherit inputs;} (inputs.import-tree ./modules)
  # 与改造前手写的那一行等价。别改成 "flake-parts": 那会把 ./modules 直接当模块求值, 立刻崩。
  flake-file.outputs = "dendritic";

  # 产物用仓库自己的 formatter (modules/flake-parts/formatter.nix 里是 alejandra)。
  # 默认是 nixfmt, 与 treefmt 的口味不同, 会让 just lint 认为 flake.nix 没格式化。
  flake-file.formatter = pkgs: pkgs.alejandra;

  # 与 modules/nix/default.nix 的 nix.settings 保持一致: 前者管系统 rebuild,
  # 这里管 flake 求值 / 裸 nix build 阶段。第三方必须带与那边相同的
  # ?priority= —— Nix 是按 priority 排序的, 不带参数的 numtide 自报 30, 会重新
  # 爬到国内镜像和 cache.nixos.org (40) 前面, 那份文件里解释过为什么不能这样。
  # 国内镜像只镜像 cache.nixos.org, 不必在此重复列出。
  # 生效条件: 这份 nixConfig 的值得先被接受一次 —— 交互式回答 y 会把它记进
  # ~/.local/share/nix/trusted-settings.json (按值做白名单), 之后照旧生效。
  # accept-flake-config = true 是另一个路子, 但它全局放行任何 flake 的 nixConfig:
  # 任何被求值的 flake 都能给你加 substituter 和公钥 —— 别为了省一次提问开它。
  # 本机管 rebuild / 换包的是 modules/nix/default.nix 生成的 /etc/nix/nix.conf,
  # 这份只影响 flake 命令自己那一段。
  # 注意: 在 direnv 下提问会卡 —— 提示由 direnv 起的 nix 进程打出, 它的 stdin
  # 不是你的 tty。要在自己的终端里回答, 就离开 repo 跑一次 nix flake check <repo 路径>。
  flake-file.nixConfig = {
    extra-substituters = [
      "https://nix-community.cachix.org?priority=30"
      "https://catppuccin.cachix.org?priority=31"
      "https://cache.numtide.com?priority=32"
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "catppuccin.cachix.org-1:noG/4HkbhJb+lUAdKrph6LaozJvAeEEZj4N732IysmU="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    ];
  };

  # follows 策略: 手工维护, 不开工具托管 (auto-follow / allfollow 都不开)。
  # 判据是 lock 的实际形状, 2026-11-19 实测 (#4):
  #   * nixpkgs 在 lock 里只有 1 个节点, 20 个非 root 节点用到它: 18 条直接指向它,
  #     另 2 条经嵌套路径过去 (bun2nix、xdg-desktop-portal-umbriel);
  #   * 26 个根 input 里没有一个存在「同名两份」—— 按名字能折叠的重复已经折完了;
  #   * 剩下的重复只有 flake-compat ×5 和 nix-systems/default ×2, 这两个名字我们
  #     没声明成根 input, 按名字 follow 折不掉, 换工具也折不掉。
  # 所以 auto-follow 换不来任何折叠, 代价却是: 每次 regen 先跑一遍 `nix flake lock`
  # (26 个 input 全部重走网络索引, 网络一抖 regen 就失败), 而且 follows 会从
  # flake.nix 里消失、由 flake-edit 每次重算 —— review 时看不到它改了什么。
  # allfollow 那类直接剪 flake.lock, 但 `just up all` 的 `nix flake update` 会把剪掉
  # 的重新长回来, 不是稳态。
  # 什么时候值得换: 任一根本 input 的同名节点数 > 1, 也就是下面这条输出不再为空:
  #   jq -r '.nodes as $n | .nodes.root.inputs|to_entries[]|.value as $v
  #          | ($n[$v].locked) as $l | select($l.type=="github")
  #          | "\($l.owner)/\($l.repo)"' flake.lock | sort | uniq -d
  # 显式关掉是决策, 不是默认值: 有人往 imports 里加 flakeModules.auto-follow 时,
  # 这里的 false 会让 regen 行为不变。
  flake-file.auto-follow.enable = false;
  flake-file.inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree.url = "github:vic/import-tree";
    den.url = "github:denful/den";
    # 自举用: 生成器自己也是被声明的 input 之一, 否则 regen 之后
    # flake.nix 里就没有它, 下次求值拿不到 flake-file。
    flake-file.url = "github:denful/flake-file";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-facter-modules.url = "github:numtide/nixos-facter-modules";
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
      # 它自己的 flake 钉的是 channels.nixos.org 的 nixexprs.tar.xz, 不 follow
      # 就会在 lock 里多出一整份独立 nixpkgs。它的 modules 不依赖 nixpkgs,
      # 只有自己的 tests/formatter 用, 所以跟着根走。
      inputs.nixpkgs.follows = "nixpkgs";
    };

    arion = {
      url = "github:hercules-ci/arion";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    pkgs-by-name-for-flake-parts.url = "github:drupol/pkgs-by-name-for-flake-parts";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-alien = {
      url = "github:thiagokokada/nix-alien";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nix-index-database.follows = "nix-index-database";
    };
    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.nixpkgs.follows = "nixpkgs";
      # 当前 rev 的 llm-agents 没有 blueprint 这个 input (lock 里也没那个节点),
      # 原先手写的 blueprint.inputs.nixpkgs.follows 从落地起就没生效过, 已删。
      inputs.treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";
      # 这两份与本 flake 的同一 rev, 不 follow 只是让 lock 里多两个节点。
      inputs.flake-parts.follows = "flake-parts";
      inputs.treefmt-nix.follows = "treefmt-nix";
    };
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    # nix-colors 要的是 nixpkgs-lib 而不是 nixpkgs, 本 flake 没有这个根 input,
    # 所以指向 flake-parts 的那一份 —— 与 flake-parts 共用, 不额外多一个节点。
    nix-colors = {
      url = "github:misterio77/nix-colors";
      inputs.nixpkgs-lib.follows = "flake-parts/nixpkgs-lib";
    };
    catppuccin = {
      url = "github:catppuccin/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-gaming = {
      url = "github:fufexan/nix-gaming";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.git-hooks.follows = "git-hooks";
    };

    # Umbriel compositor。nixpkgs 里的版本钉在旧 commit 上 (且 nixpkgs 的
    # programs.umbriel 模块缺 systemd/portal 接线), 所以直接引上游 flake:
    # 拿到最新源码 + 官方 nixosModules (会 disabledModules 掉 nixpkgs 的同名模块)。
    # follows 让上游共用本 flake 的 nixpkgs —— 只保留一份, 且与系统其余部分一致。
    umbriel = {
      url = "github:noctalia-dev/umbriel";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Linux QQ 的 Wayland 修复 (屏幕共享 / 剪贴板 / 截图闪退)。只取它的 NixOS 模块:
    # 模块用宿主 pkgs 构建它自带的 nix/package.nix, 并把 QQ 的启动脚本路径 bake 进启动器。
    # 之前这份包构建不过 (postFixup 的 sed 与上游 launcher 不同步), 所以本地 fork 了一份;
    # v0.2.14 补上了那条补丁, fork 不再需要。
    # follow nixpkgs: 它自己也声明了同一个 nixpkgs input, 不 follow 会引入第二份。
    linuxqq-wayland-fix = {
      url = "github:SHORiN-KiWATA/linuxqq-wayland-fix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    make-shell.url = "github:nicknovitski/make-shell";
    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
}
