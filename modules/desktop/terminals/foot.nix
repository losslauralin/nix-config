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

          # Noctalia 内置的 foot 模板将主题色写入 themes/noctalia, 其 apply.sh 会在 foot.ini 中插入这行 include。
          # foot 不支持热重载配置, 这行 include 让新开的窗口在启动时读取主题色。
          # 已打开的窗口由 shell 切面声明的 terminal-sequences 模板通过 OSC 序列更新颜色。
          # 官方文档要求两者配对使用, 见 https://docs.noctalia.dev/noctalia/templates/community/terminal-templates/ 。
          #
          # 这里显式声明 include 而不交给 apply.sh 插入, 因为 Home Manager 将 foot.ini 生成为只读的 store 符号链接。
          # 如果由 apply.sh 执行 cat tmp > foot.ini, 脚本会因只读文件系统以退出码 1 失败并在日志中反复报错。
          # apply.sh 使用 grep -q include.*noctalia 判重, 检测到该行已存在就会直接跳过, 两侧都不再需要写入。
          # 路径使用 ~/ 而非绝对路径, 因为 foot 会展开 ~, 从而不绑定具体机器。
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
