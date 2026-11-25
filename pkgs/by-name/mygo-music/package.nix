# MyGo Music 是基于 MyGo 框架的桌面音乐播放器，内置本地音频播放功能，其余功能由插件提供。
# 上游代码位于 https://github.com/egoist/mygo-music，这里直接重打包上游 CI 产物，避免手工维护内部 mygo build 的 ldflags 和 tags。
# purego 的 LD_LIBRARY_PATH、仅修改解释器、hicolor 图标和 installCheck 等通用 MyGo 打包不变量定义在 pkgs/lib/mkMyGoApp.nix。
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

    # 在 mkMyGoApp 默认依赖之外，应用在运行时通过 dlopen 加载这些库，用于 PulseAudio 音频输出、ALSA 后备输出、插件凭据存储 libsecret 和 Wayland。
    extraLibs = [
      alsa-lib
      libpulseaudio
      libsecret
      wayland
    ];

    # 插件的 host.webSignIn 网页登录通过 WebKitGTK 访问 HTTPS，GtkGLArea 需要硬件 GL 和 EGL 驱动目录。
    withGioTls = true;
    withDriverLink = true;

    desktopAssertions = [
      "Exec=mygo-music %U"
      "Icon=mygo-music"
      "MimeType=x-scheme-handler/mygo-music;"
    ];

    # 缺少音频输出 soname 时界面可正常显示但播放无声，因此在构建期断言这两个库文件存在。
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
