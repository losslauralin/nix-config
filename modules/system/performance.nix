# 内核性能调优策略仅通过子切面按需启用，此处不声明空的根切面。
{lossilk, ...}: {
  lossilk.system._.performance._.responsive = {
    nixos.boot = {
      kernel.sysctl."vm.swappiness" = 1;
      kernelParams = [
        "nowatchdog"
        "nosoftlockup"
        "audit=0"
        "skew_tick=1"
        "threadirqs"
        "preempt=full"
        "nohz_full=all"
      ];
    };
  };

  lossilk.system._.performance._.max = {
    includes = [
      lossilk.system._.performance._.responsive
    ];

    nixos.boot.kernelParams = [
      "usbcore.autosuspend=60"
      "workqueue.power_efficient=false"
      "cpufreq.default_governor=performance"
    ];
  };
}
