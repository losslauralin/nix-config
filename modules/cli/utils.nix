{
  lossilk.cli._.utils.homeManager = {
    pkgs,
    lib,
    ...
  }: {
    home.packages = [
      pkgs.aria2 # 支持 HTTP、FTP 和 BitTorrent 的多协议下载工具
      pkgs.choose # 替代 cut 和 awk，用于按字段切分文本
      pkgs.dua # 提供交互式磁盘空间分析
      pkgs.dust # 替代 du，可视化展示磁盘占用
      pkgs.edir # 通过 $EDITOR 批量重命名或删除文件
      pkgs.file # 检测文件类型
      pkgs.glow # 在终端中渲染 Markdown
      pkgs.isd # 提供交互式 systemd 服务浏览界面
      pkgs.ouch # 统一压缩和解压 zip、tar、zstd 等格式
      pkgs.procs # 替代 ps，彩色输出进程列表
      pkgs.psmisc # 提供 pstree、killall 和 fuser 命令
      pkgs.psutils # 提供 PDF 处理工具集
      pkgs.rclone # 同步 S3、GDrive、OneDrive 等云存储
      pkgs.ripgrep-all # 封装 ripgrep，支持搜索 PDF、压缩包和数据库
      pkgs.rsync # 执行增量文件同步
      pkgs.sd # 替代 sed，执行文本查找和替换
      pkgs.wget # 执行 HTTP 下载
      pkgs.wl-clipboard # 提供 Wayland 剪贴板命令 wl-copy 和 wl-paste
    ];

    programs = {
      bat = {
        enable = true;
        config.theme = lib.mkDefault "TwoDark";
      };
      eza = {
        enable = true;
        git = true;
        icons = "auto";
        extraOptions = [
          "--group-directories-first"
          "--header"
        ];
      };
      fd.enable = true;
      ripgrep = {
        enable = true;
        arguments = [
          "--hidden"
          "--glob=!.git/*"
          "--smart-case"
        ];
      };

      bottom.enable = true; # 替代 btop，在终端监控进程和系统资源
      tealdeer = {
        enable = true; # 提供 tldr 客户端，查询精简版 man pages
        settings.updates.auto_update = true;
      };
      zellij.enable = true; # 替代 tmux，提供终端复用功能
    };
  };
}
