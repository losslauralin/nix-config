# Nix 按 priority 升序稳定排序所有 substituter，而不是按列表声明顺序查询。
# 排序逻辑位于 Nix 源码 libstore/store-registration.cc 中的 getDefaultSubstituters。
# priority 优先取自 URL 参数 ?priority=，未指定时使用缓存站 /nix-cache-info 返回的数值。
#
# 这里必须显式声明 ?priority=。
# 各站默认返回的 priority 为 numtide 30，cachix 41，cache.nixos.org 与国内镜像 40。
# numtide 的默认优先级最高，未覆盖时 Nix 会优先向它查询所有 nixpkgs 路径。
# numtide 的 narinfo 响应需 0.9 至 1.0 秒，国内镜像需 0.07 至 0.2 秒，官方源需 0.75 秒。
# 并发拉取 nar 时 numtide 会中断连接，触发 HTTP error 206 或 curl 55 "Failed sending data to the peer"。
# fallback 无法阻止此类传输报错，最终会导致 os-switch 失败。
# 显式指定优先级后，nixpkgs 路径会在前面命中，不再向 numtide 查询。
#
# 优先级分层如下：
#   10 至 15 为国内镜像。其内容与 cache.nixos.org 一致，缺失路径在 0.1 秒内返回 404，查询开销低。
#   20 为 cache.nixos.org。国内镜像同步滞后于官方时由官方源补齐。
#   30 至 32 为第三方缓存。它们提供 den、umbriel、noctalia 等非 nixpkgs 产物，同时也缓存大量 nixpkgs 副本。
#   若第三方缓存排在官方源之前，nixpkgs 路径会转而向它们请求。
#
# 第三方缓存列表定义在 ./_substituters.nix，与 flake-file.nix 共用同一配置源。
let
  thirdParty = import ./_substituters.nix;

  substituters =
    [
      # 2026-10-11 实测 narinfo 延迟依次为 ustc 0.10s、tuna 0.11s、nju 0.15s 和 cernet 0.23s。
      # cernet 通过 302 调度至就近成员站，联通线路落到 chinanet.ustc。缺失路径在这些镜像上均在 0.1s 内返回 404，排在最前开销很低。
      "https://mirrors.ustc.edu.cn/nix-channels/store?priority=10"
      "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store?priority=11"
      "https://mirrors.nju.edu.cn/nix-channels/store?priority=13"
      "https://mirrors.cernet.edu.cn/nix-channels/store?priority=15"
      # 已移除 iscas。2026-10-11 抽查 fmt、cni-plugins、font-alias 和 bun 四个真实路径时，iscas 全部返回 404 而同级镜像全部返回 200，它的 nix-cache-info 仍在响应但 store 为空。
      # 已移除 bfsu 和 sustech，实测二者均 302 重定向到 tuna。
      # nju 曾因无响应被移除，2026-10-11 复测恢复至 0.15s 后重新加入。
      # 2026-11-23 移除 cqupt，其后端 store 故障导致全站 0.15s 返回 503，Nix 遇到 503 会指数退避重试 4 次，令每个未命中路径多等 10 至 40 秒。
      # 2026-11-25 移除 sjtu，本机到该站的 TLS 握手直接断开：站点根与 store 路径实测均 curl exit 35、约 5.1 秒，与 store 缺件无关，同一时刻 ustc 与 tuna 均返回 200。Nix 会重试 4 次再冷却 60 秒，每个未命中路径都白等。
      "https://cache.nixos.org/?priority=20"
    ]
    # 第三方缓存排在最后，它们的 narinfo 响应比国内镜像慢十几倍且 numtide 并发不稳定，只用于官方源缺失的产物。列表与公钥由 ./_substituters.nix 维护。
    ++ thirdParty.thirdPartySubstituters;

  # 下方使用 mkForce 接管整个列表，因此必须在此显式包含 cache.nixos.org-1 公钥，不依赖 nixpkgs 默认值。
  trustedPublicKeys =
    [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    ]
    ++ thirdParty.thirdPartyTrustedPublicKeys;
in {
  lossilk.nix.nixos = {
    pkgs,
    lib,
    ...
  }: {
    nix = {
      channel.enable = false;
      nixPath = ["nixpkgs=${pkgs.path}"];

      extraOptions = ''
        # connect-timeout 控制 libcurl 的 DNS、TCP 和 TLS 握手总超时。
        # 原先直连设为 5 秒，在 TUN fake-ip 代理模式下 2026-11-19 实测到 nix-community.cachix.org 的 time_appconnect 达 4.3 秒。
        # 高峰期超过 5 秒会触发超时并禁用该 binary cache 60 秒，随后整条路径重试并产生大量警告。
        # 国内镜像 0.1 秒即可完成握手，将超时放宽至 20 秒对镜像没有负面影响。
        connect-timeout = 20
        log-lines = 50
        min-free = 128000000
        max-free = 1000000000
        fallback = true
      '';
      optimise.automatic = true;

      settings = {
        trusted-users = ["root" "@wheel"];
        auto-optimise-store = true;
        experimental-features = ["nix-command" "flakes"];
        warn-dirty = false;
        tarball-ttl = 60 * 60 * 24;
        # HTTP/2 在单条 TCP 连接上多路复用，连接被重置时会使同一批下载全部失败，在按连接限速的线路上也只能占用单条连接带宽。
        # 2026-10-11 实测向 cache.numtide.com 发起 8 个并发 range 请求，HTTP/2 下 6 个失败且 curl 退出码为 000，单发请求则正常。
        # 上游议题 NixOS/nix#11352 确认关闭 HTTP/2 可规避该 curl 报错。关闭后 Nix 按 http-connections 默认值 25 建立多条独立 HTTP/1.1 连接。
        # 国内镜像延迟仅 0.1 秒，主要改善官方源与第三方缓存的稳定性。
        http2 = false;
        # 列表型选项在模块系统中会拼接合并，这里去重以避免重复查询同一缓存。
        # 带 ?priority= 与不带参数的 URL 属于不同的 StoreReference，无法合并去重。
        # catppuccin 上游模块会额外追加不带参数的缓存地址，它按自报优先级 41 排在最后，影响可忽略。
        substituters = lib.mkForce (lib.unique substituters);
        trusted-public-keys = lib.mkForce (lib.unique trustedPublicKeys);
        builders-use-substitutes = true;
      };
    };
  };
}
