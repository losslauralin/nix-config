# lossilk.system._.boot._.plymouth —— 图形启动画面 (quiet boot)。
#
# plymouth-quit 的 ExecStart 来自 plymouth 包自带的 unit 文件 (nixpkgs
# `systemd.packages = [ cfg.package ]`): `ExecStart=-@PLYMOUTH_CLIENT_DIR@/plymouth quit`。
# `boot.plymouth` 没有能改它的 option, 所以这里以 drop-in 覆盖 —— NixOS 发现 unit 已由包
# 提供时, 会把下面这段写成 plymouth-quit.service.d/overrides.conf, 而不是替换整个 unit。
#
# `--retain-splash` = plymouthd 退出时不清屏, 最后一帧留在 framebuffer 上, 等 greeter
# 接管 DRM 时被覆盖。消掉 quit 到 greeter 之间那 5.8 秒黑屏 (#47)。
{
  lossilk.system._.boot._.plymouth.nixos = {
    config,
    lib,
    ...
  }: {
    boot = {
      plymouth.enable = true;
      kernelParams = [
        "quiet"
        "udev.log_priority=3"
        "rd.systemd.show_status=false"
      ];
    };

    # 开头的 "" 不能省: drop-in 里的 ExecStart 只会往后追加, 空串那条会把包自带的
    # 那条清掉。前导 "-" 沿用上游写法, 让 quit 失败不至于把 unit 拖成 failed。
    systemd.services."plymouth-quit".serviceConfig.ExecStart = [
      ""
      "-${lib.getExe' config.boot.plymouth.package "plymouth"} quit --retain-splash"
    ];
  };
}
