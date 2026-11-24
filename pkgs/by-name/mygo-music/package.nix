# MyGo Music —— 桌面音乐播放器 (本地音频开箱即用, 其余能力来自插件; MyGo 框架)。
# 上游: https://github.com/egoist/mygo-music (重打包上游 CI 成品, 避免手抄内部 mygo build ldflags/tags)。
# 通用 MyGo 打包不变量 (purego LD_LIBRARY_PATH、仅改解释器、hicolor 图标、installCheck) 见 pkgs/lib/mkMyGoApp.nix。
{
  lib,
  callPackage,
  fetchurl,
  alsa-lib,
  libpulseaudio,
  libsecret,
  wayland,
}: let
  mkMyGoApp = callPackage ../../lib/mkMyGoApp.nix {};
in
  mkMyGoApp (finalAttrs: {
    pname = "mygo-music";
    version = "0.1.25";

    src = fetchurl {
      url = "https://github.com/egoist/mygo-music/releases/download/v${finalAttrs.version}/mygo-music-${finalAttrs.version}-linux-amd64.tar.gz";
      hash = "sha256-tGiBlasxCErTBvA2g23m5XTE/zPlZ/0mTDX3hB1kdCs=";
    };

    # 相对基座多出的 dlopen 依赖: 放音首选 PulseAudio / 退路 ALSA、插件凭据 libsecret、Wayland。
    extraLibs = [
      alsa-lib
      libpulseaudio
      libsecret
      wayland
    ];

    # 插件网页登录 (host.webSignIn) 走 WebKitGTK HTTPS; GtkGLArea 需要硬件 GL/EGL 驱动目录。
    withGioTls = true;
    withDriverLink = true;

    desktopAssertions = [
      "Exec=mygo-music %U"
      "Icon=mygo-music"
      "MimeType=x-scheme-handler/mygo-music;"
    ];

    # 放音 soname 是唯一 "界面全对、按下播放无声" 的依赖, 构建期断言其真实存在。
    extraPostFixupChecks = ''
      test -e ${lib.getLib libpulseaudio}/lib/libpulse-simple.so.0
      test -e ${lib.getLib alsa-lib}/lib/libasound.so.2
    '';

    meta = {
      description = "Desktop music player for your files, with plugins for the rest";
      longDescription = ''
        MyGo Music 播放本地音乐文件 (MP3、FLAC、Ogg Vorbis、WAV, 以及 .m4a 里的 ALAC/
        FLAC/AAC 与 .aac), 带标签、封面与 .lrc 歌词, 曲库、账号、播客、电台等能力由插件提供。
      '';
      homepage = "https://github.com/egoist/mygo-music";
      downloadPage = "https://github.com/egoist/mygo-music/releases";
      changelog = "https://github.com/egoist/mygo-music/blob/v${finalAttrs.version}/CHANGELOG.md";
      license = lib.licenses.agpl3Only;
    };
  })
