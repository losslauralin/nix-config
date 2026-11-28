# akproxy 把 Codex、Claude、Gemini、Kimi 等已有订阅接到只认 OpenAI 接口的编程工具上，
# 在本机跑一个代理进程，界面负责登录上游和开关服务。
#
# 上游 https://github.com/losslauralin/akproxy 是 Wails v3 桌面应用（Go + GTK4/WebKitGTK 6.0），
# 前端 frontend/ 为 React + Vite，构建产物由 main.go 的 //go:embed all:frontend/dist 打进二进制。
# 仓库 0 个 release（无 Linux 产物），因此从源码分两段构建：先构建 passthru.frontend，再由 buildGoModule 编 Go。
#
# 不走 source.json（非 GitHub Release 自动更新通道）；升级命令：
#   nix-update --flake akproxy --version=branch --subpackage frontend
# 若只改了 Go 代码、未动 frontend/pnpm-lock.yaml，可省略 --subpackage frontend。
# 仓库没有 LICENSE 文件，因此不声明 meta.license。
#
# 不注入 main.version，GUI 二进制自报 "dev"：上游更新器（internal/updates/provider.go）指向
# aghub-app/akproxy 的自替换二进制，在只读 /nix/store 无法安装；保持 "dev" 可让更新逻辑直接跳过。
{
  lib,
  stdenv,
  buildGoModule,
  fetchFromGitHub,
  fetchPnpmDeps,
  pnpm_10,
  pnpmConfigHook,
  nodejs_24,
  pkg-config,
  gtk4,
  webkitgtk_6_0,
}:
buildGoModule (finalAttrs: {
  pname = "akproxy";
  version = "0.3.1-unstable-2026-11-28";

  src = fetchFromGitHub {
    owner = "losslauralin";
    repo = "akproxy";
    rev = "c5091d6f110a597ec950806a6d76c9c21758d871";
    hash = "sha256-aPlwlWTokGBH0x2xmArLLBXVdPUC9ukipIkb6KC0Brg=";
  };

  # 上游的 vendor/ 是 design-skill 子模块挂载点，不是 Go 依赖树；留着会让 buildGoModule 断言失败。
  postPatch = ''
    rm -rf vendor
  '';

  vendorHash = "sha256-eliM/mCFmJAqgzuFHD57CtOHTGNOCvQ3wusojHsnFSE=";

  # daemon 不把 impureEnvVars 传进 sandbox，GOPROXY 写在推导 env 里才能传给 go-modules FOD。
  env = {
    GOPROXY = "https://goproxy.cn,direct";
  };

  tags = ["production"];

  # 只构建根包（GUI）。subPackages 留空时根包与 cmd/akproxy 输出名均为 akproxy，CLI 会静默覆盖 GUI。
  # CLI 在 postInstall 单独构建为 akproxy-cli。
  subPackages = ["."];

  nativeBuildInputs = [pkg-config];
  buildInputs = [gtk4 webkitgtk_6_0];

  # internal/desktop 登录测试读取 os.UserConfigDir()，沙箱默认 HOME=/homeless-shelter 不可写。
  preCheck = ''
    export HOME=$(mktemp -d)
  '';

  preBuild = ''
    rm -rf frontend/dist
    cp -r ${finalAttrs.passthru.frontend} frontend/dist
  '';

  ldflags = ["-s" "-w"];

  postInstall = ''
    go build -trimpath -tags production \
      -ldflags "-s -w -X akproxy/internal/cli.Version=${finalAttrs.version}" \
      -o $out/bin/akproxy-cli ./cmd/akproxy

    # 上游无 Linux 桌面入口与 512 档图标；hicolor 未声明 1024x1024，装到 512x512{,@2}。
    install -Dm644 build/appicon.png $out/share/icons/hicolor/512x512@2/apps/akproxy.png
    install -Dm644 build/appicon.png $out/share/icons/hicolor/512x512/apps/akproxy.png

    # Exec/TryExec 写绝对路径，避免被 PATH 中同名的开发期软链（如 ~/.local/bin/akproxy）抢占。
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
    ldd $out/bin/akproxy | grep -q libgtk-4
    grep -qx "Exec=$out/bin/akproxy" $out/share/applications/akproxy.desktop
    grep -qx 'Icon=akproxy' $out/share/applications/akproxy.desktop
  '';

  passthru = {
    # 挂在 passthru 上，便于单独 `nix build .#akproxy.frontend` 与 `nix-update --subpackage frontend`。
    frontend = stdenv.mkDerivation {
      pname = "akproxy-frontend";
      inherit (finalAttrs) version;
      src = "${finalAttrs.src}/frontend";

      pnpmDeps = fetchPnpmDeps {
        pname = "akproxy-frontend";
        src = "${finalAttrs.src}/frontend";
        pnpm = pnpm_10;
        fetcherVersion = 5;
        # daemon 不传 impureEnvVars（NIX_NPM_REGISTRY），通过原生 pnpmInstallFlags 指定国内镜像；
        # integrity 由 pnpm-lock.yaml 校验，换源不改输出 hash。
        pnpmInstallFlags = ["--registry=https://registry.npmmirror.com"];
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
  };

  meta = {
    description = "Desktop proxy that routes existing AI subscriptions to OpenAI-compatible coding tools";
    homepage = "https://github.com/losslauralin/akproxy";
    sourceProvenance = [lib.sourceTypes.fromSource];
    maintainers = [];
    platforms = lib.platforms.linux;
    mainProgram = "akproxy";
  };
})
