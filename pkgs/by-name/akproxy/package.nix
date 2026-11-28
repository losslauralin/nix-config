# akproxy 把 Codex、Claude、Gemini、Kimi 等已有订阅接到只认 OpenAI 接口的编程工具上，
# 在本机跑一个代理进程，界面负责登录上游和开关服务。
#
# 上游 https://github.com/losslauralin/akproxy 是 Wails v3 桌面应用：Go 外壳加 GTK4/WebKitGTK 6.0 窗口，
# 界面是 frontend/ 下的 React + Vite 应用，构建产物由 main.go 的 //go:embed all:frontend/dist 打进二进制。
# 因此只能源码构建，分两段：先用 pnpm 构建 frontend/dist，再交给 buildGoModule 编 Go。
#
# 不能重打包：这个仓库 0 个 release，只有 macOS 的 DMG 工作流（.github/workflows/macos-dmg.yml），
# 没有可复用的 Linux 产物。源固定在 main 的 3df75b4（v0.3.1 之后 12 个提交，2026-11-28）。
# 上游虽然打 tag，但 Linux 产物由维护者的发布脚本手工产出、没有 release 资产可比对，
# 因此不接 source.json 那条 GitHub Release 自动更新通道，改用 nix-update：
# 升级跑 nix-update --flake .#akproxy，由它改 rev、version 与 hash。
# 仓库没有 LICENSE 文件，因此不声明 meta.license。
#
# 不注入 main.version，二进制自报 "dev"：上游更新器（internal/updates/provider.go）指向
# aghub-app/akproxy 的 release，其 Linux 产物是自替换的可执行文件，在只读 store 上装不进去。
# 保持 "dev" 让 DownloadPendingUpdate 与 ApplyUpdate 直接返回「开发版本不执行更新」，
# 不会在用户数据目录里留下下一半的更新包。代价是「关于」里版本显示为 dev；
# 定时检查仍会跑，可在「关于」里关掉。
{
  lib,
  stdenv,
  buildGoModule,
  fetchFromGitHub,
  fetchPnpmDeps,
  nix-update-script,
  pnpm_10,
  pnpmConfigHook,
  nodejs_24,
  pkg-config,
  gtk4,
  webkitgtk_6_0,
}: let
  version = "0.3.1-unstable-2026-11-28";

  src = fetchFromGitHub {
    owner = "losslauralin";
    repo = "akproxy";
    rev = "3df75b4a9804ecb53d318f9596e663e072dabf4e";
    hash = "sha256-YlIeg9MR9NqfueLNartYaHELznWPjvJT4S3KNKmyZ2k=";
  };

  # frontend/dist 在上游被 .gitignore 忽略，仓库里没有可复用的副本，
  # 所以这段构建产物必须先单独产出，再在 preBuild 里放回去。
  frontend = stdenv.mkDerivation {
    pname = "akproxy-frontend";
    inherit version;
    src = "${src}/frontend";

    pnpmDeps = fetchPnpmDeps {
      pname = "akproxy-frontend";
      inherit version;
      src = "${src}/frontend";
      pnpm = pnpm_10;
      fetcherVersion = 5;
      # 682 个包逐个 GET tarball，registry.npmjs.org 实测 8–50 KiB/s，整轮十几分钟。
      # 镜像写在推导里而不是构建时传 NIX_NPM_REGISTRY：这台机器的 daemon 不把 impureEnvVars
      # 传进 sandbox（实测 FOO=[]），环境变量那条路根本到不了 pnpm。
      # tarball 内容由 pnpm-lock.yaml 的 integrity 校验，换源不改变本推导的输出 hash；
      # 镜像缺包时 pnpm 直接报错，不会静默回落到原站，所以不存在「假装加速」。
      # 不能用 `pnpm config set`：它内部 spawnSync 调 npm，这个推导的 PATH 里没有 npm
      # （只有 nodejs-slim 与 pnpm），直接 ENOENT。写成 pnpm 的 globalconfig 文件，
      # 之后每个 pnpm 进程都会读它，包括 `pnpm config list`，日志里能直接核对。
      # 只能追加：fetch-pnpm-deps 在第 137 行已经把 store-dir 写进同一个 rc（$HOME/.config/pnpm/rc），
      # 用 > 覆盖会把它抹掉，pnpm 退回默认 store 路径，打出来的 pnpm-store.tar.zst 只有 76 字节的空档。
      prePnpmInstall = ''
        mkdir -p "$HOME/.config/pnpm"
        echo "registry=https://registry.npmmirror.com" >> "$HOME/.config/pnpm/rc"
      '';
      hash = "sha256-6qW/JdZPlA+E82BiR5K9va5npCKPgBJgjIMwa2jK6ms=";
    };

    nativeBuildInputs = [nodejs_24 pnpm_10 pnpmConfigHook];

    buildPhase = ''
      runHook preBuild
      pnpm run build
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp -r dist/. $out/
      runHook postInstall
    '';
  };
in
  buildGoModule {
    pname = "akproxy";
    inherit version src;

    # 上游的 vendor/ 是 design-skill 子模块的挂载点，不是 Go 依赖树；GitHub tarball 里可能是空目录。
    # 源码里留着它会让 buildGoModule 在 buildPhase 断言失败，Go 依赖由 vendorHash 对应的固定输出提供。
    postPatch = ''
      rm -rf vendor
    '';

    vendorHash = "sha256-eliM/mCFmJAqgzuFHD57CtOHTGNOCvQ3wusojHsnFSE=";

    # go 模块从 proxy.golang.org 拉，实测传到一半 unexpected EOF（本机 179 KB/s，goproxy.cn 1.2 MB/s）。
    # module.nix:116 把 env 原样传给 go-modules 那个固定输出推导，所以写在这里，
    # 而 nix build 时传 GOPROXY 环境变量没用——它只列在 impureEnvVars 里，这台机器的 daemon 不传（实测）。
    # goproxy.cn 自己代理 sum.golang.org，校验仍按 go.sum 走，换源不改 vendorHash。
    env = {
      GOPROXY = "https://goproxy.cn,direct";
    };

    tags = ["production"];

    # 只构建根包。subPackages 留空时 module.nix:332 会把所有含 .go 的目录都交给 go install，
    # 根包和 cmd/akproxy 的输出名都是 akproxy，后装的 CLI 会静默覆盖 GUI，
    # 于是 bin/akproxy 变成打印 usage 的 CLI，桌面入口点了没反应。
    # CLI 在 postInstall 里单独构建成 akproxy-cli。
    subPackages = ["."];

    nativeBuildInputs = [pkg-config];

    # GUI 二进制通过 CGO 链接 GTK4 与 WebKitGTK 6.0，两者缺一都无法链接。
    buildInputs = [gtk4 webkitgtk_6_0];

    # checkPhase 里 internal/desktop 的三个登录测试调 os.UserConfigDir()，拿的是 HOME；
    # nix 沙箱里 HOME=/homeless-shelter 不可写，于是 NewRuntime 直接报
    # 「创建账号目录失败: mkdir /homeless-shelter: permission denied」，测试本身没跑。
    # 给 checkPhase 一个可写 HOME，测试照常执行；不用 doCheck = false 把整包测试关掉。
    preCheck = ''
      export HOME=$(mktemp -d)
    '';

    preBuild = ''
      rm -rf frontend/dist
      cp -r ${frontend} frontend/dist
    '';

    ldflags = ["-s" "-w"];

    # 上游 Taskfile 的 build 任务除 GUI 外还构建 cmd/akproxy 这个 CLI，发布时一起发。
    # 两个包的默认输出名都是 akproxy，这里给 CLI 加 -cli 后缀，避免覆盖主程序。
    postInstall = ''
            go build -trimpath -tags production \
              -ldflags "-s -w -X akproxy/internal/cli.Version=${version}" \
              -o $out/bin/akproxy-cli ./cmd/akproxy

            # 上游没有 Linux 桌面入口（build/ 下只有 darwin 和 windows 资源），这里补一份。
            # 图标源是 1024x1024；hicolor 的 index.theme 未声明 1024x1024 档，
            # 所以同时装到 512x512@2/apps（2 倍图）与 512x512/apps。
            install -Dm644 build/appicon.png $out/share/icons/hicolor/512x512@2/apps/akproxy.png
            install -Dm644 build/appicon.png $out/share/icons/hicolor/512x512/apps/akproxy.png

            # Exec 与 TryExec 都写绝对路径。裸名 akproxy 由启动器按 PATH 解析，
            # 用户目录里有个同名文件或开发中的 symlink（~/.local/bin/akproxy -> 仓库 build/bin/akproxy-cli）时，
            # 启动器会去拉那个文件而不是这个包里的 GUI。
            # heredoc 定界符不缩进：Nix 的缩进字符串按最小缩进剥离，正文留在第 0 列可以避免剥错行。
            mkdir -p $out/share/applications
      cat > $out/share/applications/akproxy.desktop <<EOF
      [Desktop Entry]
      Type=Application
      Name=akproxy
      Comment=Route existing AI subscriptions to OpenAI-compatible coding tools
      Exec=$out/bin/akproxy
      TryExec=$out/bin/akproxy
      Icon=akproxy
      Terminal=false
      Categories=Development;Network;
      StartupWMClass=akproxy
      EOF

            test -f $out/bin/akproxy
            test -f $out/bin/akproxy-cli
            # GUI 通过 CGO 链接 GTK4，CLI 是纯 Go 二进制没有这条动态依赖。
            # subPackages 留空时根包和 cmd/akproxy 都输出 akproxy，CLI 会静默覆盖 GUI，
            # 输出名撞车不报错，只表现为点桌面图标没反应，所以这条断言是必要的。
            ldd $out/bin/akproxy | grep -q libgtk-4
            grep -qx "Exec=$out/bin/akproxy" $out/share/applications/akproxy.desktop
            grep -qx 'Icon=akproxy' $out/share/applications/akproxy.desktop
    '';

    # 上游不发 release，只有提交可跟：--version=branch 取默认分支的最新提交，
    # 版本随之变成 unstable-YYYY-MM-DD。默认的 tag 解析在这里拿不到可比对的版本。
    # 注意 nix-update 会重算 src 与 vendorHash；fetchPnpmDeps 的 hash 它未必能一起改
    # （它在嵌套的 frontend 推导里，未实测），首次升级若报 hash 不匹配就手动补那一处。
    passthru.updateScript = nix-update-script {
      extraArgs = ["--version=branch"];
    };

    meta = {
      description = "Desktop proxy that routes existing AI subscriptions to OpenAI-compatible coding tools";
      homepage = "https://github.com/losslauralin/akproxy";
      sourceProvenance = [lib.sourceTypes.fromSource];
      maintainers = [];
      platforms = lib.platforms.linux;
      mainProgram = "akproxy";
    };
  }
