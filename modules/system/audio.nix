# lossilk.audio —— 声音服务: pipewire + rtkit, 用户进 sound/audio 组。
# 由 desktop 的 glue 切面 include (它随桌面路线走), 无桌面机器要声音时可直接 include。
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
