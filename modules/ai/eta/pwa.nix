# lossilk.ai._.eta._.pwa 是 eta 的 PWA 桌面入口，只连接 host，不运行 host。
#
# 上游 release 只提供 eta-host-* 单文件和 desktop-v* 客户端归档，没有独立的 PWA 包。
# host 提供的 web 客户端本身就是 PWA。
# apps/web/public/manifest.webmanifest 声明了 standalone 显示模式，同目录包含
# sw.js，index.html 包含 <link rel="manifest">。
# 这些构建产物已编译进 eta-host 单文件，由 host 在 127.0.0.1:8787 提供。
# 因此此处只添加一条指向该 URL 的桌面条目，不新增包或下载。
#
# 浏览器内核使用 pkgs.google-chrome，由 modules/desktop/browsers/chrome.nix 中的
# lossilk.desktop._.n._.chrome 安装。
# 此处调用 home.profileDirectory 中的 google-chrome-stable，不直接引用
# ${pkgs.google-chrome}/bin/google-chrome-stable。
# chrome 切面通过 pkgs.google-chrome.override 为 NVIDIA 传入了 VaapiOnNvidiaGPUs，
# 生成的是另一份 derivation。
# 直接引用 pkgs.google-chrome 会在 store 中多解包一份约 400MB 的 chrome，且缺少
# VA-API 参数。
# 使用 profile 中的路径可以直接复用已安装且带参数的版本，同时保持 exec 为绝对路径，
# 不依赖 PATH。
#
# default.nix 同时 include ._.desktop 和 ._.pwa，两条 launcher 条目并存。
# 上游桌面客户端的显示名保持 Eta，本条显示名为 Eta (PWA)，避免复现 #49 中的重复条目问题。
# 两者的标识完全不同:
# 本条目的 desktop id 为 eta.desktop，上游版本为 dev.eta.client.desktop。
# 本条目的图标为 eta-host 安装的 eta.png，上游版本为 dev.eta.client.png。
# 窗口 WM class 为 Eta。
_: {
  lossilk.ai._.eta._.pwa.homeManager = {config, ...}: {
    xdg.desktopEntries.eta = {
      name = "Eta (PWA)";
      genericName = "eta 客户端";
      comment = "eta 的 PWA 窗口: 连本机 eta-host (127.0.0.1:8787)";
      exec = "${config.home.profileDirectory}/bin/google-chrome-stable --app=http://127.0.0.1:8787 --class=Eta --ozone-platform-hint=auto --user-data-dir=${config.xdg.dataHome}/eta/pwa";
      icon = "eta";
      terminal = false;
      categories = ["Development"];
      startupNotify = true;
      settings.StartupWMClass = "Eta";
    };
  };
}
