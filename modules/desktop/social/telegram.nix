# lossilk.desktop._.social._.telegram 安装官方 Qt 客户端 Telegram Desktop。
#
# 本切面使用 nixpkgs 的 telegram-desktop, 主程序名为 Telegram。
# 它是原生 Qt6 程序而非 Electron 打包, 因此不需要像 qq 那样设置 ozone 和 wayland-ime 启动标志。
# Wayland 原生支持来自 buildInputs 中的 qtwayland。
# 会话运行在 Umbriel 下, Qt6 默认按 QT_QPA_PLATFORM 自动选择 wayland。
# 该包由 wrapQtAppsHook 包装, wrapper 通过 --prefix QT_PLUGIN_PATH 追加自身附带的插件目录而不覆盖原值。
# 因此继承的 QT_PLUGIN_PATH 依然有效, 可以加载由 desktop/input/fcitx5-rime-wanxiang.nix 写入的 fcitx5-qt6 platforminputcontext 插件。
# 配合 fcitx5 的 QT_IM_MODULE=fcitx, 中文输入通过 Wayland text-input 和 Qt6 immodule 工作, 与 fcitx5 的 Wayland frontend 一致。
#
# 本切面只安装软件包。缩放和语言等应用设置请在应用内调整, 不在此处写入配置。
_: {
  lossilk.desktop._.social._.telegram.homeManager = {pkgs, ...}: {
    home.packages = [pkgs.telegram-desktop];
  };
}
