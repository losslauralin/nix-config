# lossilk.desktop._.browsers._.firefox —— 日常浏览器 (Firefox)。
#
# 刻意只装包, 不用 HM 的 programs.firefox。它一旦声明了 profiles.<name> 就要接管
# profile 根目录下的 profiles.ini, 而本机的 profile 是 Firefox 自己建的 (目录名由
# 它随机生成), HM 接管等于把用户换到一个空的 `default/` profile 上, 现有书签/
# cookie/登录数据全部失效; 接管那一步还会因为 profiles.ini 是真实文件而直接
# "would be clobbered" 失败。
#
# HM 这条路换来的只有 catppuccin 的 Firefox Color 扩展主题 (往 profile 里写
# browser-extension-data/FirefoxColor@mozilla.com/storage.js), 而该扩展没装,
# user.js 和声明式书签也都没声明, 不值这个价。哪天真要声明式 user.js/书签, 再把
# 现有 profile 目录对齐到 HM 的布局, 切回 programs.firefox。
#
# 默认浏览器身份由 glue 的 BROWSER seam 决定 (见 desktop/umbriel-noctalia-desktop.nix),
# 本切面只负责装包。
#
# package = firefox-bin: 上游预编译包, 不自己编。
{
  lossilk.desktop._.browsers._.firefox.homeManager = {pkgs, ...}: {
    home.packages = [pkgs.firefox-bin];
  };
}
