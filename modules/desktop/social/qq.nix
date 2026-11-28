# 本切面配置 Linux 原生 NT 客户端 QQ, 组合使用本仓库的包 override 和上游 Wayland 修复模块。
#
# nixpkgs 的 pkgs/by-name/qq/qq 通过 makeShellWrapper 包装启动脚本, 其 commandLineArgs 默认为空串,
# 只在 NIXOS_OZONE_WL 与 WAYLAND_DISPLAY 同时非空时才追加
# --ozone-platform=wayland --enable-features=WaylandWindowDecorations --enable-wayland-ime=true --wayland-text-input-version=3。
# 全局开启 NIXOS_OZONE_WL 会把所有 Chromium 和 Electron 程序一起切到 Wayland 并改变它们的输入法路径,
# 所以这组参数在每个包自己的 commandLineArgs 中显式补充。
# fcitx5 的 Wayland frontend 依赖 text-input-v3 才能在 Electron 正文中输入。
#
# 修复包来自上游 flake inputs.linuxqq-wayland-fix 的 NixOS 模块 programs.linuxqq-wayland-fix。
# 启动器通过 LD_PRELOAD 注入四个库, 分别处理基于 portal 和 PipeWire 的屏幕共享、剪贴板、截图以及共享边框和通知条。
# 从 v0.2.19 起, QQ 直接读写 Wayland 剪贴板, 不再桥接 X11。
#
# 这里不再本地打包, 因为上游 postFixup 使用 --replace-fail 严格匹配 launcher 源码。
# 一旦 launcher 变更, 构建会直接失败而不会静默产出损坏的包。
# 升级后必须执行实际构建, 若构建失败应先检查 postFixup 是否仍匹配 launcher。
#
# 模块的 qq 选项默认指向 allowUnfree 下未修改的 pkgs.qq, 因此这里显式传入下方带 Wayland 参数的 override。
# 该包会写入启动器的 QQ_WAYLAND_FIX_QQ 并加入 systemPackages。
# 原生 QQ 的菜单项和 Icon=qq 图标都来自该包, 所以保留包本身, 只删除它的 .desktop 文件。
#
# 外部依赖不在此文件管理。屏幕共享使用 portal 的 ScreenCast, 后端由 desktop._.platform._.portal
# 和 Umbriel 的 programs.umbriel 配置提供, 缺少 portal 时模块会输出警告。截图使用 wlr-screencopy。
# 可运行 linuxqq-wayland-fix --doctor 进行自检。
{inputs, ...}: {
  # Linux QQ 的 Wayland 修复模块，解决屏幕共享、剪贴板和截图闪退问题。
  # 此处仅引入其 NixOS 模块，由宿主 pkgs 构建内置的 nix/package.nix 并将 QQ 启动脚本路径写入启动器。
  # 该包曾因 postFixup 的 sed 与上游 launcher 不同步而在本地维护 fork，v0.2.14 修复后不再需要 fork。
  # 此 input 自身声明了 nixpkgs，通过 follows 复用根 nixpkgs 避免重复引入。
  flake-file.inputs.linuxqq-wayland-fix = {
    url = "github:SHORiN-KiWATA/linuxqq-wayland-fix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  lossilk.desktop._.social._.qq.nixos = {
    pkgs,
    lib,
    ...
  }: let
    # 当前锁定的 nixos-unstable 中的 QQ 3.2.34-2026-09-24 已被腾讯 CDN 下架返回 404。
    # 临时同步 nixpkgs master 提交 b7a190e5eb 的 3.2.35-2026-11-03 源码与签名拉取逻辑；
    # 待 nixos-unstable 推进到高于 3.2.34-2026-09-24 后，此条件覆盖会自动失效，届时删除即可。
    qqSrc =
      pkgs.runCommandLocal "QQ_3.2.35_261103_amd64_01.deb"
      {
        outputHash = "sha256-feA4YjJ6u9FtonEwQTaYyVF3grJxlK/Fk7w6v5tV+aw=";
        outputHashMode = "flat";
        nativeBuildInputs = [
          pkgs.curl
          pkgs.jq
          pkgs.cacert
        ];
      }
      ''
        signedUrl=$(
          curl -fsS --retry 3 -X POST "https://im.qq.com/http2rpc/gotrpc/noauth/trpc.qqntv2.urlsign.UrlSign/GetSign" \
            -H "Content-Type: application/json" \
            -H 'x-oidb: {"uint32_command":"0x9b8e","uint32_service_type":1}' \
            -d '{"url":"https://qqdl.gtimg.cn/qqfile/QQNTV2/9.9.37/release/816b3c79/QQ_3.2.35_261103_amd64_01.deb"}' \
            | jq -er '.data.url'
        )
        curl -fL --retry 3 -o "$out" "$signedUrl"
      '';

    qq =
      (pkgs.qq.override {
        commandLineArgs = "--ozone-platform=wayland --enable-features=WaylandWindowDecorations --enable-wayland-ime=true --wayland-text-input-version=3";
      })
      .overrideAttrs (old:
        lib.optionalAttrs (old.version == "3.2.34-2026-09-24") {
          version = "3.2.35-2026-11-03";
          src = qqSrc;
        }
        // {
          # 直接删除文件而非设置 NoDisplay，使启动器菜单彻底不显示未修复入口。
          # 两条断言确保上游变更 .desktop 布局时构建立即失败，避免静默保留旧入口。
          postInstall =
            (old.postInstall or "")
            + ''
              desktop=$out/share/applications/qq.desktop
              test -e "$desktop" || {
                echo "qq.desktop: 不存在, 上游布局变了" >&2
                exit 1
              }
              rm -f "$desktop"
              test ! -e "$desktop" || {
                echo "qq.desktop: 没删掉" >&2
                exit 1
              }
            '';
        });
  in {
    imports = [inputs.linuxqq-wayland-fix.nixosModules.default];

    programs.linuxqq-wayland-fix = {
      enable = true;
      inherit qq;
    };
  };
}
