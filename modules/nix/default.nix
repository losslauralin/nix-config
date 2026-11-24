# 二进制缓存。顺序**不是**列表顺序 —— Nix 把所有 substituter 打开后按 priority 升序
# 稳定排序 (nix 源码 libstore/store-registration.cc: getDefaultSubstituters)。priority
# 取自 URL 上的 ?priority=, 没写就用该站 /nix-cache-info 自报的值。
#
# 这正是要显式写 ?priority= 的原因: 各站自报的是 numtide 30 / cachix 41 /
# cache.nixos.org 与所有国内镜像 40。numtide 那个 30 比谁都高, 于是它过去写在列表
# 第几行都没用 —— 永远第一个被问, 每条 nixpkgs 路径都先落到它头上。它 narinfo 要
# 0.9-1.0s (国内镜像 0.07-0.2s, 官方 0.75s), 并发拉 nar 时还会掉连接
# (HTTP error 206 / curl 55 "Failed sending data to the peer"), 而 fallback 只能事后
# 补救, 于是 os-switch 报错。顺序钉死后这类路径根本不会问到它。
#
#   10-14 国内镜像: 内容与 cache.nixos.org 相同, 缺的路径 0.1s 就返回 404, 很便宜。
#   20    cache.nixos.org: 镜像同步滞后于官方时的真值源。
#   30-32 第三方: 只有它们有 den / umbriel / noctalia 这类非 nixpkgs 产物, 但它们同时
#         持有大量 nixpkgs 副本 —— 只要排在官方之前, nixpkgs 就又回到它们手上了。
#
# 缓存来源都已经官方核实, 不要凭记忆加 key:
#   - nix-community: https://nix-community.org/cache/
#   - catppuccin:    上游 `catppuccin.cache.enable` 选项 (modules/desktop/appearance/catppuccin.nix)
#   - numtide:       https://cache.numtide.com (已从 cachix 迁移, 不再是 numtide.cachix.org)
let
  substituters = [
    # 2026-10-11 实测 narinfo: cqupt 0.07s / ustc 0.10s / tuna 0.11s / nju 0.15s /
    # sjtu 0.18s / cernet 0.23s (302 分发到就近成员站, 联通线路落到 chinanet.ustc)。
    # 缺的路径在这几个站上都是 0.1s 内 404, 所以镜像放最前面不亏。
    "https://mirrors.ustc.edu.cn/nix-channels/store?priority=10"
    "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store?priority=11"
    "https://mirrors.nju.edu.cn/nix-channels/store?priority=13"
    "https://mirror.sjtu.edu.cn/nix-channels/store?priority=14"
    "https://mirrors.cernet.edu.cn/nix-channels/store?priority=15"
    # iscas 不再列入: 2026-10-11 抽查 fmt / cni-plugins / font-alias / bun 四个来自
    # 真实 switch 的路径全部 404, 同级镜像全部 200 —— 它 nix-cache-info 还在响应,
    # 但 store 是空的, 留着只会给每个缺失路径白加一次问询。
    # bfsu / sustech 也不再列入: 实测 302 跳到 tuna, 等于同一个源多绕一跳。
    # nju 曾因无响应被移除过, 2026-10-11 复测已恢复 (0.15s), 重新列入。
    # cqupt 2026-11-23 移除: narinfo 全站 503 (curl 0.15s 就回 503, 是它后端 store 挂了
    # 而非线路慢), 而 nix 对 503 会按指数退避重试 4 次才踢站, 每个本地未缓存的路径白等
    # 10-40s 后才落到 ustc/tuna/官方。恢复健康后按 2026-10-11 的测法复测再加回。
    "https://cache.nixos.org/?priority=20"
    # 第三方垫底: narinfo 比国内镜像慢十几倍, 且 numtide 并发不稳, 只该用于我们自己
    # 搭不出来的上游产物。
    "https://nix-community.cachix.org?priority=30"
    "https://catppuccin.cachix.org?priority=31"
    "https://cache.numtide.com?priority=32"
    # noctalia: 只用来取 luciole (文件管理器) 的 C++/meson 构建产物 —— 那套依赖
    # 本机自己编是几百 MB 起步。自报 41, 这里显式 33: 仍排在官方之后, 不抢 nixpkgs。
    # 与 file-manager 切面里 luciole input 的 "不写 follows" 是一对: 一旦有人给它加了
    # inputs.nixpkgs.follows, 派生哈希就变, 这个 substituter 白加。
    "https://noctalia.cachix.org?priority=33"
  ];

  # 只列第三方 key。cache.nixos.org-1 必须由这里显式带上: 下面用 mkForce 接管
  # 整个列表, 不依赖 nixpkgs 默认值 (否则默认值会被丢弃)。
  trustedPublicKeys = [
    "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    "catppuccin.cachix.org-1:noG/4HkbhJb+lUAdKrph6LaozJvAeEEZj4N732IysmU="
    "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    # noctalia: 官方文档 docs/user/installation.md 原文, 逐字照抄。
    "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
  ];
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
        # 这个值覆盖的是 libcurl 的 connect 超时, 即 DNS + TCP + TLS 握手全程。原来
        # 定 5s 时走的是直连; 现在 TUN fake-ip 下每一步都要多绕一跳代理, 2026-11-19
        # 实测到 nix-community.cachix.org 的 time_appconnect 已到 4.3s, 就贴着 5s 的
        # 边 —— 高峰一冒头就是 "Connection timed out after 5000 milliseconds", 接着
        # "disabling binary cache for 60 seconds", 同一条路径还要从头重试, 于是满屏warning。
        # 国内镜像 0.1s 就握手完, 放宽到 20s 对它们没有任何代价。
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
        # HTTP/2 默认开, 但它是**一条** TCP 连接多路复用: 这条连接被重置, 同一批
        # 下载全部作废; 而按连接限速的线路上, 一条连接也就只能拿到一份带宽。
        # 证据: (1) 本机 2026-10-11 对 cache.numtide.com 发 8 个并发 range 请求,
        # h2 下 6/8 直接连接失败 (curl exit 000), 单发则正常;
        # (2) NixOS/nix#11352 —— h2 下 curl 报错, http2 = false 是确认可行的绕法;
        # (3) 有报告称 h2 在限速线路上比 h1.1 慢一个数量级, 关掉后 nix 会按
        # http-connections (默认 25) 开成多条独立连接。
        # 国内镜像 0.1s 延迟, 两种协议无所谓; 受影响的是官方和第三方缓存。
        # 想回退: 删掉这行, 它只影响传输层, 与上面的缓存顺序无关。
        http2 = false;
        # 列表型选项在模块系统里拼接合并。nixpkgs 默认已带 cache.nixos.org 的
        # URL 与公钥, 某些模块还会再追加一次; 这里去重, 避免重复查询同一个缓存。
        # 但带 ?priority= 的 URL 与不带的是两个不同的 StoreReference, 去重不了 ——
        # catppuccin 的上游模块会再追加一份不带参数的 (它没有 API 让我们改 URL),
        # 那份按自报 41 排到最后, 只会对同一个 cache 多问一次, 影响可忽略。
        substituters = lib.mkForce (lib.unique substituters);
        trusted-public-keys = lib.mkForce (lib.unique trustedPublicKeys);
        builders-use-substitutes = true;
      };
    };
  };
}
