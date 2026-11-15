# lossilk.desktop._.apps._.mygo-music —— MyGo Music: 本地文件 + 插件曲库的桌面音乐
# 播放器 (MyGo 原生 UI, 非 WebView)。
#
# 包是仓库本地 by-name 包 (pkgs/by-name/mygo-music), 重打包上游 release 的 Linux
# .tar.gz。为什么不用源码构建、自更新为什么不需要补丁、运行时库那张表怎么来的, 都写在
# 那个 derivation 开头。这里只做布线。
#
# `inputs` 取在外层: den 的 class module (homeManager) 只注入 pkgs/lib 等, 不注入
# inputs —— 写进 class module 的函数签名会在求值时炸。消费本地包的既定形态是显式取
# `inputs.self.packages.${system}.mygo-music` (同 pulse.nix / aghub.nix), 而不是
# `pkgs.mygo-music`: 后者会把"这是本地包还是 nixpkgs 包"藏起来。
#
# 只装包, 不写配置: 播放列表、喜欢的歌、登录态、插件目录都在应用自己的 XDG 目录里,
# 不是 Nix 该生成的文件 —— 同 pulse.nix / aghub.nix。
#
# 网页上的「安装」按钮是 `mygo-music://install-plugin?repo=owner/repo`: 包里的 .desktop
# 已声明 `MimeType=x-scheme-handler/mygo-music;`, 但那只说“这个应用能处理”, 不等于“默认
# 归它”。默认处理程序在用户级 mimeapps.list 里, 而那个文件是运行时状态 (GTK 应用会自己
# 重写; HM 接管后激活会以 "Existing file would be clobbered" 失败 —— 理由同
# file-manager.nix 与 ai/magpie.nix), 所以用一条激活脚本写它, 不用 xdg.mimeApps。
#
# 应用自己不会补这一条: 它只在 `mygo dev` 里调 RegisterURLScheme
# (internal/app/app.go:440 那个 mygo.IsDev() 分支), 装好的版本假定安装脚本注册过 ——
# 而 mygo 的 Linux 打包 (cmd/mygo/installscript.go, deb.go, pkgbuild.go) 里没有任何
# xdg-mime 调用, 所以 NixOS 上没人接住这个链接。
#
# 条件写而不是每次覆盖: 手动改过默认处理程序之后, 下一次激活不该把它改回去。
# `xdg-mime default` 不校验 .desktop 文件是否存在 (实测 rc=0), 所以这条与包什么时候
# 落到 profile 无关。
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
