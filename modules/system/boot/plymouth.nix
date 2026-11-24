# lossilk.system._.boot._.plymouth —— 图形启动画面 (quiet boot) 与无黑屏交接。
#
# 背景 (2026-11-24 journalctl -b 0 实测):
#   `plymouth quit --retain-splash` 留不住画面: 它只跳过 release_console, 紧接着
#   on_boot_splash_idle -> quit_program -> devices_free -> unload_driver -> drmClose,
#   内核 drm_fb_release 直接把正在 scanout 的 FB 拆掉 (Disabling [PLANE:..] because [FB:..] is removed),
#   而 fbcon 停在 Deferring console take-over 未接盘, 形成 plymouth-quit 到 greeter 首帧之间
#   5.94 s (greetd 3.84 s + greeter 会话 1.85 s + 首帧 0.25 s) 的无 DRM 持有空窗。
#
# 上游做法 (本机 plymouth-26.134.222 `plymouth --help` 已确认存在 deactivate 子命令):
#   1. plymouth-quit 改跑 `plymouth deactivate`: 经 ply_renderer_deactivate -> drmDropMaster
#      释放 DRM master 与控制台, 但不关 fd、不退出 plymouthd, scanout FB 留在内核里继续显示;
#      deactivate 失败时退回 `plymouth quit --retain-splash`, 防止 plymouthd 占着控制台卡死 greeter。
#   2. plymouth-quit-wait 改空操作并排在 plymouth-quit 之后: 原 `plymouth --wait` 等 plymouthd
#      退出会永久阻塞 After=plymouth-quit-wait.service 的 greetd.service。
#   3. 新增 plymouth-quit-late (Type=simple, 不阻塞 graphical.target): 监听当前启动日志中
#      noctalia-greeter 的 `presented first frame` (journalctl -b 0 -t noctalia-greeter -n all -f),
#      命中或 30 s 超时后再执行 `plymouth quit --retain-splash` 回收 plymouthd 与旧 FB。
#
# 需真启动验证: DRM/KMS 机制上 drmDropMaster 允许 greeter compositor 经 drmSetMaster 接管并
# page-flip 覆盖旧 FB, 但本机 NVIDIA 专有驱动 (nvidia-drm) 下的无缝切换表现仍需下次实机重启核验。
#
# 回滚方式:
#   - plymouth-quit.serviceConfig.ExecStart 改回 `["", "-${plymouthBin} quit --retain-splash"]`;
#   - 删掉 plymouth-quit-wait 覆盖块与 plymouth-quit-late unit 定义。
{
  lossilk.system._.boot._.plymouth.nixos = {
    config,
    lib,
    pkgs,
    ...
  }: let
    plymouthPkg = config.boot.plymouth.package;

    deactivateOrQuit = pkgs.writeShellApplication {
      name = "plymouth-deactivate-or-quit";
      runtimeInputs = [plymouthPkg];
      text = ''
        if plymouth deactivate; then
          exit 0
        fi
        exec plymouth quit --retain-splash
      '';
    };

    quitAfterGreeter = pkgs.writeShellApplication {
      name = "plymouth-quit-after-greeter";
      runtimeInputs = [
        plymouthPkg
        pkgs.coreutils
        pkgs.systemd
      ];
      text = ''
        if ! plymouth --ping; then
          exit 0
        fi

        # 用 FIFO + 显式 kill 避免管道关闭后 journalctl -f 挂到超时。
        # -n all + -f 同时覆盖「首帧日志早于本服务打出」与「首帧尚未打出」两种时序。
        fifo=$(mktemp -u /run/plymouth-quit-late.XXXXXX)
        mkfifo "$fifo"
        j_pid=""
        cleanup() {
          if [[ -n "$j_pid" ]]; then
            kill "$j_pid" 2>/dev/null || true
          fi
          rm -f "$fifo"
        }
        trap cleanup EXIT

        journalctl -b 0 -t noctalia-greeter -n all -f --no-pager >"$fifo" 2>/dev/null &
        j_pid=$!

        deadline=$((SECONDS + 30))
        while ((SECONDS < deadline)); do
          remaining=$((deadline - SECONDS))
          if IFS= read -r -t "$remaining" line; then
            case "$line" in
            *"presented first frame"*) break ;;
            esac
          else
            break
          fi
        done <"$fifo"

        cleanup
        trap - EXIT
        exec plymouth quit --retain-splash
      '';
    };
  in {
    boot = {
      plymouth.enable = true;
      kernelParams = [
        "quiet"
        "udev.log_priority=3"
        "rd.systemd.show_status=false"
      ];
    };

    # 1. 开头的 "" 清掉包自带的 ExecStart; 前导 "-" 沿用上游写法, 避免失败拖红 unit。
    systemd.services."plymouth-quit".serviceConfig.ExecStart = [
      ""
      "-${lib.getExe deactivateOrQuit}"
    ];

    # 2. 原 ExecStart 是 `plymouth --wait` (等 plymouthd 退出), deactivate 不会退出守护进程,
    #    必须改空操作并排在 plymouth-quit 之后, 让 greetd (After=plymouth-quit-wait.service) 紧随放行。
    systemd.services."plymouth-quit-wait" = {
      after = ["plymouth-quit.service"];
      serviceConfig.ExecStart = [
        ""
        "${pkgs.coreutils}/bin/true"
      ];
    };

    # 3. greeter 首帧上屏后再退出 plymouthd 释放旧 FB; Type=simple 不阻塞 graphical.target。
    systemd.services."plymouth-quit-late" = {
      description = "Quit Plymouth after greeter presents its first frame";
      wantedBy = ["graphical.target"];
      after = ["greetd.service"];
      serviceConfig = {
        Type = "simple";
        ExecStart = "-${lib.getExe quitAfterGreeter}";
      };
    };
  };
}
