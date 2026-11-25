# lossilk.audio 配置 PipeWire 音频服务与 rtkit，并将用户加入 sound 和 audio 组。
# 桌面环境由 desktop 的 glue 切面引入此模块，无桌面主机需要音频时可直接引入。
{
  lossilk.audio = {
    nixos = {
      security.rtkit.enable = true;
      services.pipewire = {
        enable = true;
        alsa.enable = true;
        alsa.support32Bit = true;
        pulse.enable = true;
      };
    };

    user.extraGroups = ["sound" "audio"];
  };
}
