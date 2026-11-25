# lossilk.desktop._.social._.wechat 安装微信 Linux 原生客户端。
#
# 本切面选择基于官方 AppImage 的 nixpkgs wechat 包, 而不是 wechat-uos。
# wechat-uos 的 desktop 条目包含 Exec=$out/bin/wechat-uos, 该可执行文件是 buildFHSEnv 生成的符号链接,
# 指向 /nix/store 根下的 ...-wechat-uos-...-bwrap。
# Pulse 按 Dir(realpath(Exec)) 建立图标索引, 导致 /nix/store 本身被登记为一个 key。
# 图标查找会从可执行文件路径逐级向上匹配, 使所有来自 /nix/store 的进程都命中该 key 并显示为微信图标。
# wechat 包的 desktop 条目直接取自 AppImage, nixpkgs 仅将其中的 AppRun 替换为裸命令名 wechat。
# 该命令名无法解析出绝对路径, Dir 结果落在索引跳过表中的 ".", 不会影响 /nix/store 下的其他进程。
#
# 选择 wechat 包的代价是下载源位于 web.archive.org。
# 因为上游下载链接不稳定, hash 只能锁定存档快照, 国内下载速度慢且容易阻塞在 FOD 下载阶段。
# 此外该包缺少 wechat-uos 启动器自带的输入法环境变量处理, 即设置 QT_QPA_PLATFORM=xcb,
# 并在 XMODIFIERS 包含 fcitx 时将 QT_IM_MODULE 和 GTK_IM_MODULE 设为 fcitx。
# 如果输入法或缩放异常, 需要手动补充相关环境变量。
#
# 如需换回 wechat-uos, 修改下方包名即可。
# 换回后 Pulse 进程页的所有图标都会显示为微信图标, 这只影响 Pulse 的显示, 不影响微信自身运行。
_: {
  lossilk.desktop._.social._.wechat.homeManager = {pkgs, ...}: {
    home.packages = [pkgs.wechat];
  };
}
