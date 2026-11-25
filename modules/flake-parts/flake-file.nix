# flake.nix 由本文件生成。不要手动修改 flake.nix，应修改本文件后运行 nix run .#write-flake。
# 生成器只序列化 attrset，输出文件中不会保留注释。因此原先写在 flake.nix 中的原因注释全部移至此处，放在对应配置上方。
#
# 各个 input 按消费者分散声明，每个切面模块在自己的文件中定义 flake-file.inputs.<name>。
# 本文件只保留框架和自举相关的 input，包括 flake-file、flake-parts、den、home-manager、nixpkgs 和 pkgs-by-name-for-flake-parts。
# 查找其他 input 时，直接查看使用它的消费方模块。
{inputs, ...}: let
  thirdParty = import ../nix/_substituters.nix;
in {
  imports = [
    inputs.flake-file.flakeModules.default
  ];

  flake-file.description = "A personal Nix configuration for NixOS and Home Manager.";

  # 该项指定生成的 outputs 函数。dendritic 模板展开结果如下:
  #   inputs: inputs.flake-parts.lib.mkFlake {inherit inputs;} (inputs.import-tree ./modules)
  # 这与改造前手写的 outputs 等价。不要改为 "flake-parts"，否则会把 ./modules 直接当作模块求值并立即失败。
  flake-file.outputs = "dendritic";

  # 生成的 flake.nix 使用本仓库配置的 alejandra 格式化，与 modules/flake-parts/formatter.nix 保持一致。
  # 默认的 nixfmt 与 treefmt 格式规则不一致，会导致 just lint 判定 flake.nix 未格式化。
  flake-file.formatter = pkgs: pkgs.alejandra;

  # 此处与 modules/nix/default.nix 中的 nix.settings 保持一致。
  # modules/nix/default.nix 生成 /etc/nix/nix.conf，负责系统重建和包管理。
  # 这里的 nixConfig 只影响 flake 求值和直接执行 nix build 的阶段。
  # 第三方源必须附带相同的 ?priority= 参数，因为 Nix 按 priority 排序。
  # 不带该参数时，numtide 默认声明 priority 为 30，会排在国内镜像和 priority 为 40 的 cache.nixos.org 之前。
  # 禁用该行为的详细原因记录在 modules/nix/default.nix。
  # 国内镜像只镜像 cache.nixos.org，不需要在这里重复列出。
  # 这组 nixConfig 需要先经交互确认一次。
  # 回答 y 后，Nix 会将其按值写入 ~/.local/share/nix/trusted-settings.json 白名单，后续命令自动生效。
  # 不要为了省略提示而开启 accept-flake-config = true。
  # 该选项会全局放行任意被求值 flake 的 nixConfig，允许它们添加 substituter 和公钥。
  # 在 direnv 环境下，确认提示会阻塞，因为 direnv 启动的 nix 进程的 stdin 不是用户终端。
  # 需要在终端里确认时，离开仓库目录运行一次 nix flake check <repo 路径>。
  flake-file.nixConfig = {
    extra-substituters = thirdParty.thirdPartySubstituters;
    extra-trusted-public-keys = thirdParty.thirdPartyTrustedPublicKeys;
  };

  # follows 关系手工维护，不启用 auto-follow 或 allfollow 等自动工具。
  # 根据 2026-11-19 对 flake.lock 的实测结果，即问题 #4 的核查数据，当前锁文件状态如下:
  #   * nixpkgs 在锁文件中只有 1 个节点，共有 19 个非 root 节点引用它。其中 17 个直接指向它，另 2 个经由 bun2nix 和 xdg-desktop-portal-umbriel 嵌套引用。
  #   * 24 个根 input 中不存在同名重复节点，按名称可以合并的重复项已经全部合并。
  #   * 剩余的重复节点只有 4 个 flake-compat 和 2 个 nix-systems/default。这两者都不是根 input，按名称 follow 和自动工具都无法合并。
  # 因此 auto-follow 不能减少任何重复节点，反而会引入两个代价。
  # 一是每次重新生成 flake.nix 都要先执行 nix flake lock，对全部 24 个 input 重新联网查询，网络波动就会导致生成失败。
  # 二是 follows 声明会从 flake.nix 中移除，改由 flake-edit 每次动态计算，导致代码审查时无法看到变更内容。
  # allfollow 类工具虽然可以直接裁剪 flake.lock，但运行 just up all 调用 nix flake update 时会重新恢复被裁剪的节点，无法保持稳定状态。
  # 只有当任一根 input 的同名节点数大于 1 时，才值得改为工具托管。可用下面这条命令检测，输出非空即表示出现重复:
  #   jq -r '.nodes as $n | .nodes.root.inputs|to_entries[]|.value as $v
  #          | ($n[$v].locked) as $l | select($l.type=="github")
  #          | "\($l.owner)/\($l.repo)"' flake.lock | sort | uniq -d
  # 这里显式设为 false 是固定策略，而非依赖默认值。即便后续有人在 imports 中加入 flakeModules.auto-follow，生成行为也不会改变。
  flake-file.auto-follow.enable = false;
  flake-file.inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree.url = "github:vic/import-tree";
    den.url = "github:denful/den";
    # 用于自举，生成器本身也必须声明为 input。否则重新生成后的 flake.nix 将缺少该项，下次求值无法获取 flake-file。
    flake-file.url = "github:denful/flake-file";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pkgs-by-name-for-flake-parts.url = "github:drupol/pkgs-by-name-for-flake-parts";
  };
}
