# lossilk.ai._.eta._.pwa —— eta 的 PWA 入口 (连 host, 不跑 host)。
#
# 上游没有独立的 PWA 包或产物可下 (release 里只有 eta-host-* 单文件与 desktop-v*
# 的客户端归档), 但 host serve 的 web 客户端本身就是真 PWA:
# apps/web/public/manifest.webmanifest 写着 display: standalone, 旁边有 sw.js,
# index.html 里有 <link rel="manifest"> —— 而这些构建产物是编译进 eta-host 单文件、
# 由 host 发在 127.0.0.1:8787 的。所以"入口"不需要打包任何东西, 只差一条指向那个
# URL 的桌面条目。这里就只加这一条, 不新增包、不新增下载。
#
# 浏览器内核是 pkgs.google-chrome, 本机已经由 lossilk.desktop._.n._.chrome 装上
# (modules/desktop/browsers/chrome.nix)。这里用 `home.profileDirectory` 里那个
# google-chrome-stable, 而不是 `${pkgs.google-chrome}/bin/google-chrome-stable` 那种写法:
# 那个切面装的是 `pkgs.google-chrome.override { commandLineArgs = ...; }` (NVIDIA 的
# VaapiOnNvidiaGPUs), 是另一份 derivation —— 直接引 pkgs.google-chrome 会在 store 里
# 多解包一份 ~400MB 的 chrome, 而且拿到的还是没带 vaapi 开关的那份。profile 里那个
# 恰好就是已装、已带开关的那一份, 桌面条目的 exec 也可以是绝对路径 (不靠 PATH)。
#
# 入口只有一个, 可见名字就是 Eta: eta-desktop 已停装 (default.nix 不再挂
# ._.desktop), 所以 launcher 里不会出现第二个 Eta —— #49 那个教训。若哪天真有残留,
# 与本条区分的是身份而不是名字: desktop id 是 eta.desktop (上游那份是
# dev.eta.client.desktop), 图标是 eta-host 装出来的 eta.png (上游那份是
# dev.eta.client.png), 窗口 WM class 是 Eta。
_: {
  lossilk.ai._.eta._.pwa.homeManager = {config, ...}: {
    xdg.desktopEntries.eta = {
      name = "Eta";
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
