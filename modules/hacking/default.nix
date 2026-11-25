{inputs, ...}: {
  lossilk.hacking = {
    nixos = {
      environment.etc.hosts.mode = "0644";
      programs.wireshark.enable = true;
    };

    user.extraGroups = [
      "wireshark"
    ];

    homeManager = {
      lib,
      pkgs,
      ...
    }: {
      home.packages = with pkgs; [
        wordlists
        nmap
        theharvester
        enum4linux-ng
        smbmap
        gobuster
        feroxbuster
        sherlock
        amass
        waymore
        subfinder
        alterx
        dnsx
        naabu
        httpx
        nuclei
        uncover
        cloudlist
        tlsx
        notify
        mapcidr
        interactsh
        katana
        cvemap
        shuffledns
        massdns
        uro
        secrethound
        inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.gf

        sqlmap
        bruno
        arjun
        exploitdb
        responder
        # 暂时移除 netexec。nixpkgs 的 netexec 固定使用 python312，而当前锁定的默认版本为 python314，Hydra 不再构建 python312 集合，导致整条闭包 248 个 derivation 需要本地编译。
        # 其中 anyio 4.14.2 的测试在 CPython 3.12.15 起失败，追踪编号为 nixpkgs#570271，进而阻断整个系统配置构建。
        # 等 nixpkgs 锁定推进到包含 anyio 4.15.1 的版本后再恢复，该修复已于 2026-10-02 通过提交 20f328cd 进入 staging。
        # netexec
        python3Packages.impacket

        aircrack-ng
        volatility3
        binwalk
        exiftool
        stress-ng

        wireshark
        bettercap
        python3Packages.scapy
        mitmproxy
        # mitmproxy2swagger 依赖未覆盖的 python3Packages.mitmproxy，该模块在 aioquic 1.3 及以上版本被标记为 broken，见 pkgs/development/python-modules/mitmproxy/default.nix 第 173 行。
        # pkgs.mitmproxy 自身已把 aioquic 锁定到 aioquic_1_2，这里施加相同的覆盖，避免 home.file.manpath 触发 man-db 求值失败。
        (mitmproxy2swagger.override {
          python3 = python3.override {
            packageOverrides = _final: final: {
              aioquic = final.aioquic_1_2;
            };
          };
        })

        thc-hydra
        hashcat
        hashcat-utils
        john

        whatweb
        zap
        ffuf
        xh
        wpscan
        dalfox
        wafw00f
        graphw00f

        ghidra
        imhex
        social-engineer-toolkit
        python314Packages.bloodyad
        tor-browser
        (writeScriptBin "cyberchef" ''
          #!${pkgs.runtimeShell}
          exec ${lib.getExe' xdg-utils "xdg-open"} ${cyberchef}/share/cyberchef/index.html
        '')

        rustscan
        metasploit
      ];
    };
  };
}
