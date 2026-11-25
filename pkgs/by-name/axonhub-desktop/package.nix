# AxonHub Desktop 是 AI 网关的本地图形界面应用，基于 MyGo 框架，使用 GTK3 和 WebKitGTK 前端。
# 上游代码位于 https://github.com/looplj/axonhub 的 cmd/axonhub-desktop 目录。
# purego 的 LD_LIBRARY_PATH、仅修改解释器、hicolor 图标和 installCheck 等通用 MyGo 打包不变量定义在 pkgs/lib/mkMyGoApp.nix。
{
  lib,
  callPackage,
  fetchurl,
  fontconfig,
  gtk-layer-shell,
  libsecret,
  wayland,
}: let
  mkMyGoApp = callPackage ../../lib/mkMyGoApp.nix {};
in
  mkMyGoApp (finalAttrs: {
    pname = "axonhub-desktop";
    version = "1.0.0-rc.5";

    src = fetchurl {
      url = "https://github.com/looplj/axonhub/releases/download/v${finalAttrs.version}/axonhub-desktop-${finalAttrs.version}-linux-amd64.tar.gz";
      hash = "sha256-w2OFMfWJ+zd8YgNLwxbiVbnPjCh70dH0Uy3oIHNZdnM=";
    };

    # 应用在 mkMyGoApp 默认依赖之外通过 dlopen 加载这些库，用于字体、layer-shell、凭据存储和 Wayland 客户端。
    extraLibs = [
      fontconfig
      gtk-layer-shell
      libsecret
      wayland
    ];

    withDesktopSchemas = true;
    withGioTls = true;

    meta = {
      description = "Desktop app for the AxonHub AI gateway: one local endpoint for OpenAI, Anthropic and Gemini APIs";
      longDescription = ''
        GUI for AxonHub: the gateway server runs embedded in the app and listens
        on loopback only, and the panel talks to it over that loopback address.
        The app being open is what keeps the gateway reachable; quitting it
        closes the endpoint. Settings (port, LAN sharing, database) live in the
        app's own config.yml.
      '';
      homepage = "https://github.com/looplj/axonhub";
      downloadPage = "https://github.com/looplj/axonhub/releases";
      changelog = "https://github.com/looplj/axonhub/releases/tag/v${finalAttrs.version}";
      # 上游项目整体采用 Apache-2.0 许可证，类型转换目录 llm/ 采用 LGPL-3.0，依据上游 NOTICE 第 2 条。
      license = [lib.licenses.asl20 lib.licenses.lgpl3];
    };
  })
