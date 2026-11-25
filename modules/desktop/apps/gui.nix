# 本切面只安装用户确认需要的 GUI 应用。
# 不要在此处添加未经确认的软件集合。
{
  lossilk.desktop._.gui.homeManager = {pkgs, ...}: {
    home.packages = [
      pkgs.libreoffice
      pkgs.remmina
      pkgs.thunderbird
    ];
  };
}
