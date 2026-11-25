{
  lossilk.system._.xdg = {
    nixos.xdg.terminal-exec.enable = true;

    homeManager = {config, ...}: {
      xdg = {
        enable = true;
        autostart = {
          enable = true;
          readOnly = true;
        };
        userDirs = {
          enable = true;
          createDirectories = true;
          setSessionVariables = true;
          desktop = null;
          templates = null;
          # 显式指定音乐目录。设为 null 时 XDG_MUSIC_DIR 不会被定义，`xdg-user-dir MUSIC`
          # 会回退到 $HOME，导致音乐播放器将整个家目录扫描为音乐库。
          music = "${config.home.homeDirectory}/Music";
          publicShare = null;
          projects = "${config.home.homeDirectory}/projects";
        };
      };

      home.sessionVariables = {
        ANDROID_USER_HOME = "${config.xdg.dataHome}/android";
        BUN_INSTALL_GLOBAL_DIR = "${config.xdg.dataHome}/bun";
        BUN_INSTALL_BIN = "${config.home.homeDirectory}/.local/bin";
        CARGO_HOME = "${config.xdg.dataHome}/cargo";
        CUDA_CACHE_PATH = "${config.xdg.cacheHome}/nv";
        DOTNET_CLI_HOME = "${config.xdg.dataHome}/dotnet";
        GOPATH = "${config.xdg.dataHome}/go";
        GRADLE_USER_HOME = "${config.xdg.dataHome}/gradle";
        _JAVA_OPTIONS = "-Djava.util.prefs.userRoot=${config.xdg.configHome}/java";
        LESSHISTFILE = "${config.xdg.cacheHome}/less/history";
        MPLAYER_HOME = "${config.xdg.configHome}/mplayer";
        NODE_REPL_HISTORY = "${config.xdg.stateHome}/node_repl_history";
        NPM_CONFIG_INIT_MODULE = "${config.xdg.configHome}/npm/config/npm-init.js";
        NPM_CONFIG_CACHE = "${config.xdg.cacheHome}/npm";
        NPM_CONFIG_PREFIX = "${config.xdg.stateHome}/npm";
        NXC_PATH = "${config.xdg.configHome}/nxc";
        NUGET_PACKAGES = "${config.xdg.cacheHome}/NuGetPackages";
        OCTAVE_HISTFILE = "${config.xdg.cacheHome}/octave-hsts";
        OCTAVE_SITE_INITFILE = "${config.xdg.configHome}/octave/octaverc";
        STACK_ROOT = "${config.xdg.dataHome}/stack";
        # 此处不迁移 Pi 的 agent 目录，保留上游默认路径 ~/.pi/agent。
        # 此前曾通过 home.sessionVariables 设置 PI_CODING_AGENT_DIR = ~/.config/pi/agent，
        # 但该变量仅作用于登录会话，不会传入 systemd 系统服务。
        # Paseo daemon 启动的 pi 子进程无法获取该环境变量，会回退到默认目录。
        # 这导致子进程无法读取存放 axonhub key 的 auth.json，扩展不注册 provider，
        # 界面中的 custom models 全部丢失。
        # skills 目录同理。上游文档要求路径为 <agent-dir>/skills/，迁移后会与实际读取位置不一致。
        PYTHON_HISTORY = "${config.xdg.configHome}/python/history";
        WINEPREFIX = "${config.xdg.dataHome}/wine";
        XCOMPOSECACHE = "${config.xdg.cacheHome}/X11/xcompose";
        _Z_DATA = "${config.xdg.dataHome}/z";
      };
    };
  };
}
