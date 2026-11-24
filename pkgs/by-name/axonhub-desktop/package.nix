# AxonHub Desktop —— AI 网关的本地 GUI 应用 (MyGo 框架, GTK3 + WebKitGTK 前端)。
# 上游: https://github.com/looplj/axonhub (cmd/axonhub-desktop)
# 通用 MyGo 打包不变量 (purego LD_LIBRARY_PATH、仅改解释器、hicolor 图标、installCheck) 见 pkgs/lib/mkMyGoApp.nix。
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

    # 相对基座多出的 dlopen 依赖: 字体、layer-shell、凭据库、Wayland 客户端。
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
      # 上游整体 Apache-2.0, 类型转换目录 llm/ 是 LGPL-3.0 (上游 NOTICE 第 2 条)。
      license = [lib.licenses.asl20 lib.licenses.lgpl3];
    };
  })
