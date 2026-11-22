{
  lossilk.system._.boot._.plymouth.nixos.boot = {
    plymouth.enable = true;
    kernelParams = [
      "quiet"
      "plymouth.debug" # 临时诊断: 落盘 /var/log/plymouth-debug.log, 定性 renderer 为何没出画面
      "udev.log_priority=3"
      "rd.systemd.show_status=false"
    ];
  };
}
