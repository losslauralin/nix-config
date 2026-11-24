# lossilk.system._.boot._.quiet —— 静默启动 (不启 Plymouth)。
#
# 单卡 NVIDIA 跑 Plymouth 易触发 DRM 接管黑屏与热拔花屏，直接省去启动画面，
# 靠静默内核参数维持黑屏直达 greeter；TPM2 解锁失败需要输密时，
# systemd-ask-password-console 会写 tty0 唤醒 fbcon 弹出密码提示。
{
  lossilk.system._.boot._.quiet.nixos = {
    boot.kernelParams = [
      "quiet"
      "udev.log_priority=3"
      "rd.systemd.show_status=false"
    ];
  };
}
