# lossilk.desktop._.apps._.mygo-music 配置 MyGo Music 桌面音乐播放器。
# MyGo Music 支持本地文件和插件曲库，采用 MyGo 原生界面，不使用 WebView。
#
# 该软件包来自仓库本地的 pkgs/by-name/mygo-music，重新打包了上游发布的 Linux .tar.gz 压缩包。
# 不采用源码构建的原因、自更新无需补丁的原因以及运行时库列表的来源均记录在该 derivation 顶部，此处只负责切面配置。
#
# `inputs` 必须在外层函数参数中获取。
# den 的 homeManager 类模块只注入 pkgs 和 lib 等参数，不注入 inputs，将其写入类模块签名会导致求值失败。
# 与 pulse.nix 一致，消费本地包时显式引用 `inputs.self.packages.${system}.mygo-music`，而不使用 `pkgs.mygo-music`，以明确区分本地包和 nixpkgs 包。
#
# 与 pulse.nix 一致，本切面只安装软件包，不生成配置文件。
# 播放列表、收藏歌曲、登录状态和插件目录均存放在应用自身的 XDG 目录中，不由 Nix 管理。
#
# 网页上的 "安装" 按钮使用 `mygo-music://install-plugin?repo=owner/repo` 链接。
# 软件包内置的 .desktop 文件声明了 `MimeType=x-scheme-handler/mygo-music;`，但这只表示应用能处理该协议，并不将其设为默认处理程序。
# 默认处理程序记录在用户级的 mimeapps.list 中。
# 与 file-manager.nix 的原因相同，GTK 应用会自行重写该运行时状态文件，若由 Home Manager 通过 xdg.mimeApps 管理，激活时会报错 "Existing file would be clobbered"。
# 因此本切面使用激活脚本写入默认关联，而不是使用 xdg.mimeApps。
#
# 应用自身不会在正式环境中注册该协议，它只在 internal/app/app.go 第 440 行的 `mygo.IsDev()` 分支内，即运行 `mygo dev` 时调用 RegisterURLScheme。
# 正式发布版本假定安装脚本已完成注册，但上游 Linux 打包文件 cmd/mygo/installscript.go、deb.go 和 pkgbuild.go 均未调用 xdg-mime，因此 NixOS 上默认没有程序处理该链接。
#
# 激活脚本采用条件写入而非每次覆盖，确保用户手动修改默认处理程序后不会被下次激活还原。
# 实测 `xdg-mime default` 不校验 .desktop 文件是否存在且返回码为 0，因此该脚本的执行顺序不依赖软件包何时安装到 profile。
{inputs, ...}: {
  lossilk.desktop._.apps._.mygo-music.homeManager = {
    pkgs,
    lib,
    ...
  }: {
    home.packages = [
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.mygo-music
    ];

    home.activation.mygoMusicScheme = lib.hm.dag.entryAfter ["writeBoundary"] ''
      mimeFile="''${XDG_CONFIG_HOME:-$HOME/.config}/mimeapps.list"
      if ! grep -qx 'x-scheme-handler/mygo-music=mygo-music.desktop' "$mimeFile" 2>/dev/null; then
        run --silence ${pkgs.xdg-utils}/bin/xdg-mime default mygo-music.desktop x-scheme-handler/mygo-music
      fi
    '';
  };
}
