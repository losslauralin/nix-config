# eta host —— 单个 Bun 进程: Web 应用 + SQLite + agent 运行时 + LLM 网关。
# 上游: https://github.com/0xfe-project/eta
#
# 上游只发编译好的单文件 (eta-host-linux-x64 / -darwin-arm64 / -windows-x64.exe),
# 源码构建要 bun install 43 个 workspace 包 + 内嵌 web + CLIProxyAPI 的平台包,
# 不是一个 fetchFromGitHub 能重放的东西 —— 所以是重打包 (同 piliplus / pulse),
# 不是从源码构建。
#
# 不 patchelf —— 实测: 复制一份后 `patchelf --set-interpreter <nix 的 ld-linux>`
# 再跑 `--version`, 直接段错误 (rc=139)。Bun 的单文件可执行把 payload 追加在 ELF
# 之后, 靠头部记录的偏移自定位, patchelf 重写头就把它拆了。所以整个文件原样
# install, 运行时由 host 的 programs.nix-ld 供给 ld-linux (本仓库
# modules/system/nix-ld.nix, 已在本机 host 的 includes 里)。
#
# 自更新: `eta-host upgrade` 和 Settings → Update 都是先下载、校验, 再 rename
# 覆盖正在跑的那个可执行 (apps/eta/src/upgrade/upgrade.ts 的 swapIn(execPath)),
# store 路径只读 → 必然停在那一步, 数据库不动。升级 = 改 version + hash 重 build。
# 同理别用 `install-service`: 它自己写 systemd user unit, 服务由切面声明。
{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  nix-update-script,
  bash,
  git,
  gh,
  curl,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "eta";
  version = "0.5.0-rc.7";

  src = fetchurl {
    url = "https://github.com/0xfe-project/eta/releases/download/v${finalAttrs.version}/eta-host-linux-x64";
    hash = "sha256-dXxxO1ScnP9vrKwcMhe7GyaQ1yoSkyXdBA3XBHnZ8PU=";
  };

  # 图标按固定 tag 取, 不跟 version 走: 它是装饰, 而 `nix-update` 只重算 src 的
  # hash —— 图标 URL 跟着 version 变的话, 升一次版本就留一个旧 hash 把构建打坏。
  logo = fetchurl {
    url = "https://raw.githubusercontent.com/0xfe-project/eta/v0.1.7/apps/web/public/Eta-Logo.png";
    hash = "sha256-I2lGa5EL/kAEAtp49HA/1aRgBCtRlIPVZRLObp8imsM=";
  };

  dontUnpack = true;
  nativeBuildInputs = [makeWrapper];

  # 不引 autoPatchelfHook (理由见文件头)。顺手关掉, 免得将来有人加上 hook 再踩一遍。
  dontAutoPatchelf = true;

  # 同理别让 fixup 阶段 strip: Bun 的单文件可执行靠文件内的偏移自定位 payload,
  # strip 改写那些偏移, 它当场退化成裸 bun —— 把 `--host 127.0.0.1` 的地址当成要
  # 运行的脚本路径, 报 `File not found "127.0.0.1"` 然后退出 (0.3.0 实测: 上游
  # 397518816 字节, strip 后 397517360)。上面那句 "整个文件原样 install" 靠这行
  # 成立, 不是靠 install 本身。
  dontStrip = true;

  installPhase = ''
    install -Dm755 $src $out/libexec/eta/eta-host
    # hicolor index.theme 到 512x512@2/apps (= 1024px) 为止, 不认 1024x1024/apps;
    # 两档同装, 保证 Eta PWA (icon = "eta") 在 launcher 里正常显示图标。
    install -Dm644 $logo $out/share/icons/hicolor/512x512@2/apps/eta.png
    install -Dm644 $logo $out/share/icons/hicolor/512x512/apps/eta.png

    # agent 的 bash / git / gh 从 PATH 找: host 把这份 PATH 记进它拉起的东西
    # (会话的工具、daemon 的环境), 缺了就是会话里跑不了 git。
    makeWrapper $out/libexec/eta/eta-host $out/bin/eta-host \
      --suffix PATH : ${lib.makeBinPath [bash git gh curl]}
  '';

  # `just up eta-host` 推这个包: 走 scripts/up-pkgs.sh —— 拿 release 元数据里的
  # `digest: sha256:` 换 hash, 不下载 asset。asset 名不带版本号 (`eta-host-linux-x64`),
  # 由 any 通道在 v* 里挑带它的那条 release (同一 repo 还挂着 desktop-v* 的发布)。
  # 图标钉在固定 tag (见上), 所以它不用跟着动。注意它推的是当时最新的 release ——
  # 想把 eta 钉在某个 rc 期间就别跑它。
  passthru.updateScript = nix-update-script {};

  meta = {
    description = "eta host: one process for the web app, SQLite memory and always-on agents";
    homepage = "https://github.com/0xfe-project/eta";
    license = lib.licenses.mit;
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    platforms = ["x86_64-linux"];
    mainProgram = "eta-host";
  };
})
