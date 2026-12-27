# eta host (upstream pre-release from 0xfe-project/eta, includes official jj WorkspaceAdapter)
# is a single Bun executable combining the web app, SQLite store, agent runtime, and LLM gateway.
#
# Temporarily switched from the personal fork losslauralin/eta (fork-eta-host-jj-v0.6.0-rc.19.1)
# back to upstream 0xfe-project/eta pre-release (v0.6.1-rc.5+). Keep the pkgs/by-name/eta-host-jj
# attribute name so host wiring stays minimal while testing upstream behavior.
# 从源码构建需要 bun install 安装 43 个 workspace 包、内嵌前端和 CLIProxyAPI 平台包，无法通过单个 fetchFromGitHub 复现，因此本包采用二进制重打包。
#
# 此处不能执行 patchelf。实测对副本运行 `patchelf --set-interpreter` 后再执行 `--version` 会直接段错误退出，返回码 139。
# Bun 单文件可执行程序把 payload 追加在 ELF 数据之后，通过文件头记录的偏移自定位，patchelf 重写 ELF 头会破坏偏移。
# 因此程序原样安装，运行时由宿主通过 modules/system/nix-ld.nix 的 programs.nix-ld 提供 ld-linux。
#
# 自更新功能 `eta-host upgrade` 与界面中的 Settings Update 都会在下载校验后调用 apps/eta/src/upgrade/upgrade.ts 中的 swapIn 覆盖当前可执行文件。
# 由于 Nix store 路径只读，自更新必然在该步中止且不影响数据库，升级需运行 `just up eta-host-jj` 更新 source.json 中的 version 与 hash 后重新构建。
# 同理不要运行 `install-service`，systemd user unit 由配置切面声明。
{
  lib,
  stdenv,
  callPackage,
  fetchurl,
  makeWrapper,
  bash,
  git,
  gh,
  curl,
  jujutsu,
}: let
  rel = callPackage ../../lib/fetchGitHubRelease.nix {} ./source.json;
in
  stdenv.mkDerivation {
    pname = "eta";
    inherit (rel) version src;

    # 图标固定在 tag v0.1.7，不随 version 变动。
    # `up-pkgs.py` 只会更新 source.json 中主产物的 hash，若图标 URL 随 version 变化，升级版本后会留下过期 hash 导致构建失败。
    logo = fetchurl {
      url = "https://raw.githubusercontent.com/0xfe-project/eta/v0.1.7/apps/web/public/Eta-Logo.png";
      hash = "sha256-I2lGa5EL/kAEAtp49HA/1aRgBCtRlIPVZRLObp8imsM=";
    };

    dontUnpack = true;
    nativeBuildInputs = [makeWrapper];

    # 显式关闭 autoPatchelf，防止后续引入 autoPatchelfHook 时破坏 Bun 单文件偏移，原因见文件头部说明。
    dontAutoPatchelf = true;

    # 禁止 fixup 阶段执行 strip。Bun 单文件可执行程序依赖文件内偏移定位 payload，strip 改写偏移后会使其退化为裸 bun，把 `--host 127.0.0.1` 误当作脚本路径并报错 `File not found "127.0.0.1"`。
    # 0.3.0 版本实测原文件为 397518816 字节，strip 后变为 397517360 字节。
    dontStrip = true;

    installPhase = ''
      install -Dm755 $src $out/libexec/eta/eta-host
      # hicolor index.theme 最高支持 512x512@2/apps，不识别 1024x1024/apps。
      # 同时安装两档尺寸，确保 Eta PWA 图标 eta 在启动器中正常显示。
      install -Dm644 $logo $out/share/icons/hicolor/512x512@2/apps/eta.png
      install -Dm644 $logo $out/share/icons/hicolor/512x512/apps/eta.png

      # agent 子进程与 jj 任务工作区通过 PATH 查找 bash、git、gh、curl 和 jj，host 会把当前 PATH 传递进会话与守护进程环境。
      makeWrapper $out/libexec/eta/eta-host $out/bin/eta-host \
        --suffix PATH : ${lib.makeBinPath [bash git gh curl jujutsu]}
    '';

    # 运行 `just up eta-host-jj` 时由 scripts/up-pkgs.py 从 0xfe-project/eta 的 release 元数据 `digest: sha256:` 计算 hash 并写回 source.json，不下载安装包。
    # 资产文件名 eta-host-linux-x64 不含版本号；up-pkgs.py 不按 tag 前缀筛选，而是通过 source.json 的 any 通道遍历全部 release，取带该资产的 published_at 最新一条（自动跳过不含该资产的 desktop-v*）。
    # 图标固定在旧 tag，升级时不需要改动。

    meta = {
      description = "eta host (upstream pre-release): one process for the web app, SQLite memory and always-on agents";
      homepage = "https://github.com/0xfe-project/eta";
      license = lib.licenses.mit;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      platforms = ["x86_64-linux"];
      mainProgram = "eta-host";
    };
  }
