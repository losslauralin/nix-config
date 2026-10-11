{
  description = "A personal Nix configuration for NixOS and Home Manager.";

  outputs = inputs: inputs.flake-parts.lib.mkFlake {inherit inputs;} (inputs.import-tree ./modules);

  nixConfig = {
    # 与 modules/nix/default.nix 的 nix.settings 保持一致: 前者管系统 rebuild,
    # 这里管 flake 求值 / 裸 `nix build` 阶段。第三方必须带与那边相同的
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
    # 不是你的 tty。要在自己的终端里回答, 就离开 repo 跑一次 `nix flake check
    # <repo 路径>`。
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

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree.url = "github:vic/import-tree";
    den.url = "github:denful/den";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-facter-modules.url = "github:numtide/nixos-facter-modules";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    arion = {
      url = "github:hercules-ci/arion";
      inputs.nixpkgs.follows = "nixpkgs";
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
      inputs.blueprint.inputs.nixpkgs.follows = "nixpkgs";
      inputs.treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";
    };
    # Paseo 需要这个 input 提供两样 nixpkgs 没有的东西: NixOS module
    # (services.paseo) 和 Electron 桌面包 (packages.desktop)。daemon 的包另
    # 取 pkgs.paseo —— 两份都用得上, 见 modules/ai/paseo.nix。
    #
    # 钉 release tag, 不跟默认分支: 裸 url 会让 lock 漂到未发布的 master
    # commit 上 (曾经漂到 v0.11.2 之后 21 个 commit)。升级 = 改这个 tag。
    #
    # tag 必须跟 pin 的 nixpkgs 里 pkgs.paseo 的版本一致 (现在两边都是 0.11.2):
    # desktop 用 .override { paseo = pkgs.paseo; } 借 nixpkgs 那份 npmDeps, 而
    # 那是某个 package-lock.json 的 npm 缓存 —— 版本错开就对不上, 上游
    # desktop-package.nix 也把 "Same lockfile, same content" 写成前提。两侧都
    # 没有工具盯着: tag 引用 nix flake update 不会动, nixpkgs 那侧随 nixpkgs
    # 自己走, 所以改版本时两处一起看。
    paseo = {
      url = "github:getpaseo/paseo/v0.11.2";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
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
    # follow nixpkgs: 它自己也声明了同一个 nixpkgs 输入, 不 follow 会引入第二份。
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

    # NixKits: 只为了其中的 obs-bilibili-stream —— B 站直播时在 OBS 菜单里扫码
    # 登录 → 取 RTMP 地址与推流码。网页端的第三方开播入口对低粉账号不展示推流码,
    # 这个插件用登录态直接调 API 拿, 省掉每次开播先去网页点一遍。
    # 只取 overlays.default (纯新增属性, 不覆盖 nixpkgs 里的包, 那些改上游包的
    # patch 在它另一个 overlay 里, 没引), 以及 flake-parts/nixpkgs.nix 里那一句。
    # follows: 同其余输入 —— 不 follow 会引入第二份 nixpkgs。
    # 它自身还带两个非 nixpkgs 输入: flake-utils 与一个指向 GitHub API
    # (llama.cpp releases/latest) 的非 flake input, 后者会被钉进 flake.lock。
    nixkits = {
      url = "github:Kihara777/NixKits";
      inputs.nixpkgs.follows = "nixpkgs";
      # 上游把 llama-cpp-ver 钉在 releases/latest —— 一个会动的地址, 上游一发版
      # 就让我们整个 flake 求值失败 (narHash mismatch), 而那份 35 KB 的 JSON 我们
      # 一个字节都不用。
      #
      # 它只喂 nixkits 的 llama-cpp-rocm, 那里的读法是
      #   tryEval (fromJSON (readFile f)).tag_name  →  失败就回退 nixpkgs 的版本
      # 所以换成一个不可变的 JSON 就行, 不需要它还带 tag_name。
      # 不用 releases/tags/<tag>: 那份 JSON 里的 download_count 会变, 等于换个
      # 姿势复发。git/refs 的响应没有这类字段。
      inputs.llama-cpp-ver.url = "file+https://api.github.com/repos/ggml-org/llama.cpp/git/refs/tags/v0.6.0";
    };
  };
}
