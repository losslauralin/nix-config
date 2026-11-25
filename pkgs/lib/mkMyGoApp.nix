# 本构造器用于重打包基于 Go、GTK3 和 WebKitGTK 的 MyGo 非 PIE ET_EXEC 桌面应用。
# 该文件位于 pkgs/lib/ 而非 pkgs/by-name/，因此不暴露为 flake package。
#
# 本构造器封装了四条 NixOS 打包不变量：
#   1. 将裸 soname 的 dlopen 依赖经 lib.getLib 传入 LD_LIBRARY_PATH，避免指向 glib-bin 和 pango-bin 等无效路径。
#   2. 仅通过 patchelf --set-interpreter 修补动态链接器，且必须在 wrapProgram 之后执行，绝不写入 RPATH。
#      非 PIE ET_EXEC 的 .dynstr 没有余量，写入 RPATH 会将 DYNAMIC 段移入只读首页，导致 ld.so 触发 SIGSEGV。
#   3. 将 1024px 图标同时安装到 hicolor/512x512@2/apps 和 512x512/apps，因为 hicolor 的 index.theme 未声明 1024x1024 目录。
#   4. 在构建期校验 desktop 中的 Exec 和 Icon 字段、GSettings schema 目录、GIO gnutls 模块和 ELF 解释器，并确认程序启动后能够自行退出。
{
  lib,
  stdenv,
  makeWrapper,
  patchelf,
  nix-update-script,
  addDriverRunpath,
  at-spi2-core,
  cairo,
  gdk-pixbuf,
  glib,
  glib-networking,
  gsettings-desktop-schemas,
  gtk3,
  libayatana-appindicator,
  libepoxy,
  libsoup_3,
  libx11,
  pango,
  webkitgtk_4_1,
}: let
  # 所有 MyGo GTK3 和 WebKitGTK 应用共用的运行时 dlopen 库。
  baseLibs = [
    at-spi2-core
    cairo
    gdk-pixbuf
    glib
    gtk3
    libayatana-appindicator
    libepoxy
    libsoup_3
    libx11
    pango
    webkitgtk_4_1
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

        runtimeLibs = map lib.getLib (baseLibs ++ extraLibs);
        schemaDirs =
          ["${gtk3}/share/gsettings-schemas/${gtk3.name}"]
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
          test -d ${gtk3}/share/gsettings-schemas/${gtk3.name}/glib-2.0/schemas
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

        passthru.updateScript = nix-update-script {};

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
