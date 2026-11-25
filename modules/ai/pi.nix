{inputs, ...}: {
  flake-file.inputs.llm-agents = {
    url = "github:numtide/llm-agents.nix";
    inputs.nixpkgs.follows = "nixpkgs";
    # 当前 rev 的 llm-agents 不含 blueprint input，flake.lock 中也无此节点，因此不配置
    # blueprint.inputs.nixpkgs.follows。
    inputs.treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";
    # 这两个 input 与本 flake 指向同一 rev，配置 follows 以避免在 flake.lock 中重复
    # 生成两个节点。
    inputs.flake-parts.follows = "flake-parts";
    inputs.treefmt-nix.follows = "treefmt-nix";
  };

  lossilk.ai._.pi.homeManager = {pkgs, ...}: {
    home.packages = [
      inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.pi
      pkgs.nodejs
    ];
  };
}
