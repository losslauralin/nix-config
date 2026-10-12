# lossilk.desktop._.browsers._.firefox —— 日常浏览器 (Firefox)。
#
# 与同目录 chrome.nix 的差别: chrome 只往 home.packages 里塞一个改过启动参数的包,
# 这里走 HM 的 programs.firefox —— 只有它管 profile (profiles.ini / user.js /
# 书签), 声明式书签是它的子选项 profiles.<name>.bookmarks.settings。默认浏览器
# 身份本身由 glue 的 BROWSER seam 决定 (见 desktop/umbriel-noctalia-desktop.nix),
# 本切面只负责装包 + 管配置, 不自己导 sessionVariables。
#
# 不显式写 configPath: home.stateVersion 26.05 下 HM 的默认值已经是
# `${xdg.configHome}/mozilla/firefox`, 与 Firefox 157 自己用的 profile 根目录
# 一致 (~/.mozilla/firefox 在火狐改用 XDG 目录后已不再使用)。
#
# package = firefox-bin: 上游预编译包, 不自己编。
{
  lossilk.desktop._.browsers._.firefox.homeManager = {pkgs, ...}: {
    programs.firefox = {
      enable = true;
      package = pkgs.firefox-bin;

      # 空 profile 也够: 声明出 profiles.<name> 才会生成 profiles.ini 并接管
      # profile 目录, 之后的设置/书签都加在这个属性下面。
      profiles.default = {
        # catppuccin 的 firefox 主题是扩展形式的, autoEnable 会给每个已声明的
        # profile 写 extensions.settings, 于是必须显式承认接手这些设置
        # (HM 的 assertion 要求), 否则求值直接失败。
        extensions.force = true;
      };
    };
  };
}
