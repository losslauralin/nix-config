# lossilk.ai._.eta._.desktop 是 eta 的桌面客户端，只连接 host，不运行 host。
#
# 本切面已加入 default.nix 的 includes，与 pwa.nix 的 PWA 条目并存。
# 上游 desktop-v* 仍在发版，package.nix 的版本与 hash 由 `just up` 从 release
# 元数据维护，不手工改。
# 两个切面都保留的原因:
#   * 删除 desktop 后会丢失 pkgs/by-name/eta-desktop 的打包细节，包括 nsh 生成的
#     20 项目录结构、普通 ELF 需要 patchelf 而 Bun 单文件启动器不能 patchelf 的
#     差异，以及不覆盖上游 dev.eta.client.desktop 的处理。
#   * PWA 条目只添加一条指向本机 host 的入口，不额外下载，浏览器内核复用
#     modules/desktop/browsers/chrome.nix 安装的 chrome。
#
# 本切面不额外编写桌面入口，因为上游发行归档已包含入口文件。
# eta-desktop-linux-x64.tar.gz 解压后包含 App 目录、dev.eta.client.desktop 和
# dev.eta.client.png，由 nsh 的 package_linux 生成。
# 上游 docs/release.md 的 "Desktop app" 表注明产物包含 "App directory and desktop
# entry"，并由 pkgs/by-name/eta-desktop 安装到 $out/share/applications 和
# $out/share/icons。
# 若在此再写一条入口，launcher 中会多出一条重复的 Eta 条目。
#
# 数据目录与 host.nix 中的命令行版本共用 ~/.eta。
# 连接配置单独保存在 ~/.local/share/dev.eta.desktop/stable/connection.json。
{inputs, ...}: {
  lossilk.ai._.eta._.desktop.homeManager = {pkgs, ...}: let
    eta-desktop = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.eta-desktop;
  in {
    home.packages = [eta-desktop];

    # nsh 启动时会读取 /proc/self/exe 并向 $XDG_DATA_HOME/applications/dev.eta.client.desktop 写入带 X-NSH-Generated=true 的入口。
    # 该入口会把易变的 store hash 固化到可变状态、绕过 bin/eta-desktop wrapper，并遮蔽 profile 中的正式入口。
    # 用只读 symlink 占位指向包内 .desktop（不含 X-NSH-Generated=true），阻止 nsh 覆写并保持声明式同步。
    xdg.dataFile."applications/dev.eta.client.desktop" = {
      source = "${eta-desktop}/share/applications/dev.eta.client.desktop";
      force = true;
    };
  };
}
