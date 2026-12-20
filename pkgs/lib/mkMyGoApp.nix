# 本构造器用于重打包基于 Go 和 GTK/WebKitGTK 的 MyGo 非 PIE ET_EXEC 桌面应用。
# 该文件位于 pkgs/lib/ 而非 pkgs/by-name/，因此不暴露为 flake package。
#
# 通过 gtkVersion 选择 GTK 栈（默认 3，仅支持 3 和 4）：
#   - GTK3 栈：at-spi2-core、gtk3、libayatana-appindicator、libepoxy、webkitgtk_4_1，供 pulse 等旧应用使用。
#   - GTK4 栈：gtk4、gtk4-layer-shell、webkitgtk_6_0，并附带 GStreamer 运行时库与插件目录，
#     因为 GTK4 版 mygo-music 用 GStreamer 解码 AAC，且 WebKitGTK 6.0 依赖 appsink 和 autoaudiosink。
#   两栈共享 cairo、fontconfig、gdk-pixbuf、glib、harfbuzz、libsoup_3、libx11、pango 等基础运行时库。
#
# 本构造器封装了四条 NixOS 打包不变量：
#   1. 将裸 soname 的 dlopen 依赖经 lib.getLib 传入 LD_LIBRARY_PATH，避免指向 glib-bin 和 pango-bin 等无效路径。
#   2. 仅通过 patchelf --set-interpreter 修补动态链接器，且必须在 wrapProgram 之后执行，绝不写入 RPATH。
#      非 PIE ET_EXEC 的 .dynstr 没有余量，写入 RPATH 会将 DYNAMIC 段移入只读首页，导致 ld.so 触发 SIGSEGV。
#   3. 将 1024px 图标同时安装到 hicolor/512x512@2/apps 和 512x512/apps，因为 hicolor 的 index.theme 未声明 1024x1024 目录。
#   4. 在构建期校验 desktop 中的 Exec 和 Icon 字段、GSettings schema 目录、GIO gnutls 模块、所选 GTK 栈的关键 soname 和 ELF 解释器，并确认程序启动后能够自行退出。
{
  lib,
  stdenv,
  makeWrapper,
  patchelf,
  addDriverRunpath,
  at-spi2-core,
  cairo,
  fontconfig,
  gdk-pixbuf,
  glib,
  glib-networking,
  gsettings-desktop-schemas,
  harfbuzz,
  gst_all_1,
  gtk3,
  gtk4,
  gtk4-layer-shell,
  libayatana-appindicator,
  libepoxy,
  libsoup_3,
  libx11,
  pango,
  webkitgtk_4_1,
  webkitgtk_6_0,
}: let
  # 所有 MyGo GTK 和 WebKitGTK 应用共用的运行时 dlopen 库。
  baseLibs = [
    cairo
    fontconfig
    gdk-pixbuf
    glib
    harfbuzz
    libsoup_3
    libx11
    pango
  ];
in
  attrsFn:
    stdenv.mkDerivation (
      finalAttrs: let
        args =
          if builtins.isFunction attrsFn
          then attrsFn finalAttrs
          else attrsFn;

        inherit (args) pname version src meta;
        extraLibs = args.extraLibs or [];
        withDesktopSchemas = args.withDesktopSchemas or false;
        withGioTls = args.withGioTls or false;
        withDriverLink = args.withDriverLink or false;
        desktopAssertions = args.desktopAssertions or ["Exec=${pname}" "Icon=${pname}"];
        extraPostFixupChecks = args.extraPostFixupChecks or "";

        gtkVersion =
          if (args.gtkVersion or 3) == 3 || (args.gtkVersion or 3) == 4
          then args.gtkVersion or 3
          else throw "mkMyGoApp: unsupported gtkVersion ${builtins.toString (args.gtkVersion or 3)} (expected 3 or 4)";
        isGtk4 = gtkVersion == 4;
        gtkPkg =
          if isGtk4
          then gtk4
          else gtk3;

        gtkStackLibs =
          if isGtk4
          then [
            gtk4
            gtk4-layer-shell
            webkitgtk_6_0
            gst_all_1.gstreamer
            gst_all_1.gst-plugins-base
          ]
          else [
            at-spi2-core
            gtk3
            libayatana-appindicator
            libepoxy
            webkitgtk_4_1
          ];
        # GTK4 应用的 GStreamer 插件：base 提供 appsink/appsrc/audioconvert，
        # good 提供 WebKitGTK 所需的 autoaudiosink，libav 提供 mygo-music 解码 AAC 的 avdec_aac。
        gstPluginDirs = lib.optionals isGtk4 [
          "${lib.getLib gst_all_1.gstreamer}/lib/gstreamer-1.0"
          "${lib.getLib gst_all_1.gst-plugins-base}/lib/gstreamer-1.0"
          "${lib.getLib gst_all_1.gst-plugins-good}/lib/gstreamer-1.0"
          "${lib.getLib gst_all_1.gst-libav}/lib/gstreamer-1.0"
        ];

        runtimeLibs = map lib.getLib (baseLibs ++ gtkStackLibs ++ extraLibs);
        schemaDirs =
          ["${gtkPkg}/share/gsettings-schemas/${gtkPkg.name}"]
          ++ lib.optional withDesktopSchemas "${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}";
        wrapArgs =
          [
            "--prefix"
            "XDG_DATA_DIRS"
            ":"
            (builtins.concatStringsSep ":" schemaDirs)
            "--prefix"
            "LD_LIBRARY_PATH"
            ":"
            (lib.makeLibraryPath runtimeLibs)
          ]
          ++ lib.optionals isGtk4 [
            "--prefix"
            "GST_PLUGIN_SYSTEM_PATH_1_0"
            ":"
            (builtins.concatStringsSep ":" gstPluginDirs)
          ]
          ++ lib.optionals withGioTls [
            "--suffix"
            "GIO_EXTRA_MODULES"
            ":"
            "${glib-networking}/lib/gio/modules"
          ]
          ++ lib.optionals withDriverLink [
            "--prefix"
            "LD_LIBRARY_PATH"
            ":"
            "${addDriverRunpath.driverLink}/lib"
          ];
      in {
        inherit pname version src;

        nativeBuildInputs = [
          makeWrapper
          patchelf
        ];

        buildInputs = runtimeLibs;

        # MyGo 发布的 .tar.gz 将文件平铺在根目录，没有单一顶层目录。
        sourceRoot = ".";

        installPhase = ''
          runHook preInstall

          install -Dm755 ${pname} $out/bin/${pname}
          install -Dm444 ${pname}.desktop $out/share/applications/${pname}.desktop

          desktopFile=$out/share/applications/${pname}.desktop
          ${lib.concatMapStringsSep "\n" (line: ''grep -qx ${lib.escapeShellArg line} "$desktopFile"'') desktopAssertions}

          # hicolor 的 index.theme 最高仅声明 512x512@2/apps，对应 1024px，未声明 1024x1024/apps。
          # 同时安装两个尺寸目录，以兼容高分屏和普通屏幕应用。
          install -Dm444 ${pname}.png $out/share/icons/hicolor/512x512@2/apps/${pname}.png
          install -Dm444 ${pname}.png $out/share/icons/hicolor/512x512/apps/${pname}.png

          runHook postInstall
        '';

        postFixup = ''
          test -d ${gtkPkg}/share/gsettings-schemas/${gtkPkg.name}/glib-2.0/schemas
          ${lib.optionalString isGtk4 ''
            test -e ${lib.getLib gtk4}/lib/libgtk-4.so.1
            test -e ${lib.getLib webkitgtk_6_0}/lib/libwebkitgtk-6.0.so.4
            test -e ${lib.getLib gtk4-layer-shell}/lib/libgtk4-layer-shell.so.0
            test -e ${lib.getLib gst_all_1.gstreamer}/lib/libgstreamer-1.0.so.0
            test -e ${lib.getLib gst_all_1.gst-plugins-base}/lib/libgstapp-1.0.so.0
            test -f ${lib.getLib gst_all_1.gst-plugins-base}/lib/gstreamer-1.0/libgstapp.so
            test -f ${lib.getLib gst_all_1.gst-plugins-good}/lib/gstreamer-1.0/libgstautodetect.so
            test -f ${lib.getLib gst_all_1.gst-libav}/lib/gstreamer-1.0/libgstlibav.so
          ''}
          ${lib.optionalString withDesktopSchemas ''
            test -d ${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}/glib-2.0/schemas
          ''}
          ${lib.optionalString withGioTls ''
            ls ${glib-networking}/lib/gio/modules | grep -q gnutls
          ''}
          ${extraPostFixupChecks}

          wrapProgram $out/bin/${pname} ${lib.escapeShellArgs wrapArgs}

          # 此步骤必须在 wrapProgram 之后执行，此时原二进制文件已被移动到 .${pname}-wrapped。
          patchelf --set-interpreter ${stdenv.cc.bintools.dynamicLinker} $out/bin/.${pname}-wrapped
        '';

        doInstallCheck = true;
        installCheckPhase = ''
          test -x "$(patchelf --print-interpreter $out/bin/.${pname}-wrapped)"

          rc=0
          out=$(timeout 60 $out/bin/${pname} 2>&1) || rc=$?
          echo "installCheck: ${pname} rc=$rc" >&2
          [ -n "$out" ] || out="(无输出)"
          echo "$out" >&2
          if [ "$rc" -ge 124 ]; then
            echo "installCheck: ${pname} 没能自己退出 (rc=$rc) —— ELF/loader 那一层坏了" >&2
            exit 1
          fi
        '';

        meta =
          {
            sourceProvenance = [lib.sourceTypes.binaryNativeCode];
            maintainers = [];
            platforms = ["x86_64-linux"];
            mainProgram = pname;
          }
          // meta;
      }
    )
