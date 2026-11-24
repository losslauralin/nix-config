# 静默启动内核参数，不启用 Plymouth。
# 单卡 NVIDIA 上 `plymouth deactivate` 无法留住画面，只保留内核静默参数，开机黑屏直接进入 greeter。
# TPM2 解锁失败时，systemd-ask-password-console 向 tty0 输出文本，触发 fbcon 接管并显示密码提示。
{
  lossilk.system._.boot._.quiet.nixos = {
    boot.kernelParams = [
      "quiet"
      "udev.log_priority=3"
      "rd.systemd.show_status=false"
    ];
  };
}
