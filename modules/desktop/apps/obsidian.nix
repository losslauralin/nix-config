# Obsidian 是基于 Electron 打包的知识库客户端。
#
# 本模块使用 Home Manager 的 `programs.obsidian` 而不直接加入 `home.packages`，具体原因如下:
#   - 该模块会在 `obsidian.json` 中登记由 `vaults.<name>.target` 指定的 vault 列表。
#     直接安装包不会创建该索引，首次启动时需要在 GUI 中逐个执行 "Open folder as vault"。
#   - 本配置只声明 `vaults`，不声明 settings、插件和 snippet。
#     app.json、appearance.json 和 community-plugins.json 属于应用运行期改写的状态文件，
#     由 Obsidian 自行维护，否则每次 switch 会覆盖用户在 GUI 中修改的偏好。
#   - 该模块在 activation 阶段执行合并而非覆盖。
#     模块使用 `jq -s '.[0] * .[1]'` 合并已有的 `obsidian.json`，不会清除窗口位置和最近 vault 等运行期键值。
#   - 该模块会将 `updateDisabled = true` 写入 `obsidian.json`。
#     由于 Nix store 只读，应用内自动更新必然失败，关闭它可以避免无效的重启提示。
#
# Electron 的 wrapper 仅在 `NIXOS_OZONE_WL` 非空且 `WAYLAND_DISPLAY` 存在时，
# 才追加 `--ozone-platform=wayland --enable-wayland-ime=true --wayland-text-input-version=3`。
# 该环境变量用于仅对个别程序启用 Wayland。本机运行纯 Wayland 的 Umbriel，
# 未全局设置 `NIXOS_OZONE_WL`，因此这里参照 `qq.nix` 通过包的 `commandLineArgs` 显式传入以下启动参数:
#   - `text-input-v3` 是 fcitx5 Wayland 前端唯一的输入通道。
#     缺少该参数时 Obsidian 正文编辑器无法接收中文输入，fcitx5-rime-wanxiang 依赖该协议。
#   - Umbriel 使用 client-side decoration 模型。
#     缺少 `WaylandWindowDecorations` 时窗口没有服务端边框，会显示为无边框窗口。
# 该包是预编译 Electron 应用，不存在 Qt 或 GTK 的 immodule 路径问题，不需要 Qt 包装处理。
_: {
  lossilk.desktop._.apps._.obsidian.homeManager = {pkgs, ...}: {
    programs.obsidian = {
      enable = true;
      package = pkgs.obsidian.override {
        commandLineArgs = "--ozone-platform=wayland --enable-features=WaylandWindowDecorations --enable-wayland-ime=true --wayland-text-input-version=3";
      };

      # vault 是普通 Markdown 目录，内容在应用内写入，不由 Nix 管理。此处只登记路径。
      # 在 x86_64-linux 上 Obsidian 是原生 Linux 桌面程序，因此 target 使用相对于 $HOME 的路径，
      # 与 xdg.userDirs 中的 Documents 目录一致。
      vaults.notes.target = "Documents/notes";
    };
  };
}
