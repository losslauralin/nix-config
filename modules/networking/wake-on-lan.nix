# 启用 Wake-on-LAN，允许通过 magic packet 唤醒以太网卡。
# 该功能同时需要 BIOS 和网卡硬件支持。
{
  lossilk.networking._.wake-on-lan.nixos.systemd.network.links."10-wol" = {
    matchConfig.Type = "ether";
    linkConfig.WakeOnLan = "magic";
  };
}
