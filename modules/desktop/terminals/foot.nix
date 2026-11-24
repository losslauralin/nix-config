{
  lossilk.desktop._.terminals._.foot.homeManager = {
    config,
    lib,
    ...
  }: {
    programs.foot = {
      enable = true;
      settings = {
        main = {
          font = "JetBrainsMono Nerd Font:size=12";
          pad = "4x4";

          # Noctalia 的内置 foot 模板把主题色写进 themes/noctalia, 再由它自己的
          # apply.sh 往 foot.ini 插这行 include。foot 不支持热重载配置, 这行负责
          # 让每个新开的窗口一启动就读到主题色; 已开着的窗口由 shell 方面声明的
          # terminal-sequences 模板用 OSC 序列广播。官方文档要求两者配对使用:
          # https://docs.noctalia.dev/noctalia/templates/community/terminal-templates/
          #
          # include 在这里声明, 而不是留给 apply.sh 去插: HM 把 foot.ini 落成只读
          # store 符号链接, apply.sh 的 `cat tmp > foot.ini` 会以 "只读文件系统"
          # 退出 1 (日志里反复报错); 且 apply.sh 以 `grep -q include.*noctalia`
          # 判重, 已经存在就整个跳过, 于是两侧都不再需要写入。
          # 用 ~/ 而非绝对路径: foot 会展开 ~, 路径因此不绑定任何一台机器。
          include = "~/.config/foot/themes/noctalia";
        };
        bell.system = "no";
        scrollback.lines = 50000;
      };
    };

    # 由终端切面自己导出 TERMINAL seam，跟随 programs.foot.package 走。
    home.sessionVariables.TERMINAL = lib.mkDefault (lib.getExe config.programs.foot.package);
  };
}
