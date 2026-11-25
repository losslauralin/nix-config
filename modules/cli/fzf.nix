{
  lossilk.cli._.fzf.homeManager = {
    programs.fzf = {
      enable = true;
      # Ctrl-R 命令历史搜索由 atuin 负责，fzf 仅用于文件查找和补全。
      historyWidget.command = "";
      defaultCommand = "fd --type f --hidden --follow --exclude .git";
      defaultOptions = [
        "--height 40%"
        "--layout=reverse"
        "--border"
      ];
    };
  };
}
