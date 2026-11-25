# 配置 SSH 远程访问能力。
# agent 和 server 作为显式子切面拆分，不设通用 ssh 根切面，因为两者没有需要隐式启用的共享行为。
#
# agent 切面除启用 ssh-agent 外，还配置了通过 SSH 访问 GitHub 的代理方案。
# 本机网络环境下 github.com:22 虽然 TCP 可达，但 SSH 密钥交换会被中断，因此必须连接 ssh.github.com:443 并经过本地 clash 的 HTTP 代理。
# clash 的 TUN 模式不足以绕过该限制，因为默认规则会将该域名设为 DIRECT，所以仍需显式配置 ProxyCommand。
{
  lossilk.networking._.ssh._.agent.homeManager = {pkgs, ...}: {
    services.ssh-agent.enable = true;

    programs.ssh = {
      enable = true;

      # Home Manager 的 programs.ssh 自带一组隐式默认值，包含 ForwardAgent=false、AddKeysToAgent=no 和 ServerAliveInterval=0 等项，未来版本会移除这些默认值并改为报错。
      # 下方 settings."*" 已显式声明全部键，其中 AddKeysToAgent 和 ServerAliveInterval 为本仓库有意调整的值。
      # 因此关闭 enableDefaultConfig 不会改变实际行为，仅用于消除迁移警告。
      enableDefaultConfig = false;

      # 下方 ProxyCommand 通过显式 store 路径引用 netcat，不依赖系统 PATH 中的 nc。
      # 下方的 "*" 块必须覆盖 Home Manager 隐式默认值列表中的全部键，否则关闭 enableDefaultConfig 后未声明的键会退回 OpenSSH 内置默认值。
      # 例如 AddKeysToAgent 退回 no 会导致 ssh-agent 无法自动缓存密钥。
      settings = {
        # 定义全局默认参数，覆盖 Home Manager 从旧版 matchBlocks 迁移来的默认值。
        # 原默认值将 AddKeysToAgent 和 ForwardAgent 设为 no，导致上方的 ssh-agent 不会自动加载密钥。
        # 这里将 AddKeysToAgent 改为 yes，使密钥在首次使用时自动加入 agent。
        "*" = {
          AddKeysToAgent = "yes";
          ForwardAgent = false;
          Compression = false;
          ServerAliveInterval = 60;
          ServerAliveCountMax = 3;
          HashKnownHosts = false;
          UserKnownHostsFile = "~/.ssh/known_hosts";
          ControlMaster = "no";
          ControlPath = "~/.ssh/master-%r@%n:%p";
          ControlPersist = "no";
        };

        # 属性名不能写作 github.com，因为 Nix 会将带点的属性路径解析为 github 下的嵌套属性 com，导致该配置块无法正确渲染。
        # 这里使用不带点的属性名，并通过显式 header 指定 Host 匹配模式。
        github = {
          header = "Host github.com";
          # 将 HostName 和 Port 指向 GitHub 的 443 SSH 端点。
          HostName = "ssh.github.com";
          Port = 443;
          User = "git";
          IdentityFile = "~/.ssh/id_ed25519";
          IdentitiesOnly = true;
          # 7897 端口是 clash 的 HTTP 和 SOCKS 混合监听端口，并非 TUN 网卡，更换端口时只需修改此行。
          # 此处不添加 `|| nc %h %p` 直连回落，因为实测在 TUN 模式下直连 22 和 443 端口均会超时。
          # 添加回落会把 clash 未启动的明确错误掩盖为连接超时，增加排查难度。
          ProxyCommand = "${pkgs.netcat}/bin/nc -X connect -x 127.0.0.1:7897 %h %p";
        };
      };
    };
  };

  lossilk.networking._.ssh._.server.nixos = {
    services.openssh = {
      enable = true;
      openFirewall = true;
    };
  };
}
