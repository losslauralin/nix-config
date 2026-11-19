{inputs, ...}: {
  flake-file.inputs.llm-agents = {
    url = "github:numtide/llm-agents.nix";
    inputs.nixpkgs.follows = "nixpkgs";
    # 当前 rev 的 llm-agents 没有 blueprint 这个 input (lock 里也没那个节点),
    # 原先手写的 blueprint.inputs.nixpkgs.follows 从落地起就没生效过, 已删。
    inputs.treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";
    # 这两份与本 flake 的同一 rev, 不 follow 只是让 lock 里多两个节点。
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
