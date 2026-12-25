{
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
        pkgs.local.gf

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
        mitmproxy2swagger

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
