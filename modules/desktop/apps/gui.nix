# 本切面只安装用户确认需要的 GUI 应用。
# 不要在此处添加未经确认的软件集合。
# 邮件客户端已由 omamail 取代 thunderbird，见 desktop._.apps._.omamail。
{
  lossilk.desktop._.gui.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.libreoffice
      pkgs.remmina
    ];
  };
}
