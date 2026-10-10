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
        # netexec 暂时摘掉: nixpkgs 的 netexec 把 python 钉在 python312, 而 python312
        # 是 Hydra 不再构建的旧集合 (本 pin 的默认已经是 python314), 整条闭包 248 个
        # drv 都得现场构建; 其中 anyio-4.14.2 的测试从 CPython 3.12.15 起就是坏的
        # (nixpkgs#570271), 于是整个 system switch 构建不出来 (toplevel -> etc ->
        # home-manager 一路挂在这条链上)。
        # 等 pin 走过 anyio 4.15.1 (nixpkgs 20f328cd, 2026-10-02 已进 staging) 再放回。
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
        firefox-bin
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
