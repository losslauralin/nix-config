# lossilk.desktop._.social._.wechat —— 微信 (Linux 原生客户端)。
#
# 选 nixpkgs 的 `wechat` (官方 AppImage) 而不是 `wechat-uos`:
#   - `wechat-uos` 的 desktop 条目里是 `Exec=$out/bin/wechat-uos`, 而那个 bin 是
#     buildFHSEnv 生成的符号链接, 指向 store 根下的 `…-wechat-uos-…-bwrap`。
#     Pulse 按 `Dir(realpath(Exec))` 建图标索引, 于是 "/nix/store" 本身被登记成
#     一个 key; 图标查找从可执行文件逐级往上走, 所有 store 里的进程都撞上它,
#     满屏变成微信图标。`wechat` 的 desktop 条目直接取自 AppImage, nixpkgs 只把
#     里面的 `AppRun` 换成裸命令名 `wechat` —— 解析不出绝对路径, Dir 落在 "."
#     (索引的跳过表里), 不会污染 store。
#   - 代价: 包从 web.archive.org 取 (上游下载链接不稳定, hash 只能锁存档快照),
#     国内取包慢, 容易卡在 FOD 下载上; 也少了 `wechat-uos` launcher 自带的输入法
#     处理 (设 `QT_QPA_PLATFORM=xcb`, 并在 `XMODIFIERS` 含 fcitx 时设
#     `QT_IM_MODULE`/`GTK_IM_MODULE=fcitx`), 输入法/缩放不对就得自己补。
#
# 想换回 `wechat-uos` 就把下面改回去; 代价是 Pulse 进程页的图标全变成微信图标
# (只影响 Pulse 的显示, 不影响微信本身)。
_: {
  lossilk.desktop._.social._.wechat.homeManager = {pkgs, ...}: {
    home.packages = [pkgs.wechat];
  };
}
