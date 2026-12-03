{inputs, ...}: {
  flake-file.inputs.llm-agents = {
    url = "github:numtide/llm-agents.nix";
    inputs.nixpkgs.follows = "nixpkgs";
    # 当前 rev 的 llm-agents 不含 blueprint input，flake.lock 中也无此节点，因此不配置
    # blueprint.inputs.nixpkgs.follows。
    # 上游 rev 877e6ad 起删除了 llm-agents/treefmt-nix 与 llm-agents/bun2nix/treefmt-nix，
    # 对它配 follows 会得到 "override for a non-existent input 'treefmt-nix'" 警告，故不再配置。
    # 剩下的 flake-parts 与本 flake 指向同一 rev，配置 follows 以避免在 flake.lock 中重复生成节点。
    inputs.flake-parts.follows = "flake-parts";
  };

  lossilk.ai._.pi.homeManager = {pkgs, ...}: {
    home.packages = [
      inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.pi
      pkgs.nodejs
    ];
  };
}
