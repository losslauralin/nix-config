# MyGo 桌面应用 (Go + GTK3/WebKitGTK 非 PIE ET_EXEC) 的共享重打包构造器。
# 放在 pkgs/lib/ (pkgs/by-name/ 之外), 不暴露为 flake package。
#
# 集中封装四条跨包反复踩坑的 NixOS 不变量:
#   1. 裸 soname dlopen 依赖经 lib.getLib 规整进 LD_LIBRARY_PATH (避免 glib-bin/pango-bin 死路径);
#   2. 只补动态链接器 (patchelf --set-interpreter) 且必须排在 wrapProgram 之后, 绝不写 RPATH
#      (非 PIE ET_EXEC .dynstr 无余量, 写 RPATH 会把 DYNAMIC 搬进只读首页导致 ld.so SIGSEGV);
#   3. 1024px 图标同时装到 hicolor/512x512@2/apps 与 512x512/apps (hicolor index.theme 未声明 1024x1024);
#   4. 构建期断言: desktop Exec/Icon、GSettings schema 目录、GIO gnutls 模块、ELF 解释器存在且启动可自退。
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
  # 所有 MyGo GTK3/WebKitGTK 应用共用的运行时 dlopen 库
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

        # MyGo 发布的 .tar.gz 将文件平铺在顶层, 无单一顶层目录。
        sourceRoot = ".";

        installPhase = ''
          runHook preInstall

          install -Dm755 ${pname} $out/bin/${pname}
          install -Dm444 ${pname}.desktop $out/share/applications/${pname}.desktop

          desktopFile=$out/share/applications/${pname}.desktop
          ${lib.concatMapStringsSep "\n" (line: ''grep -qx ${lib.escapeShellArg line} "$desktopFile"'') desktopAssertions}

          # hicolor index.theme 到 512x512@2/apps (= 1024px) 为止, 不认 1024x1024/apps;
          # 两档同装以兼容高分屏与普通档消费者。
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

          # 必须在 wrapProgram 之后: 真二进制已被挪到 .${pname}-wrapped。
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
