# 本文件定义主机 GPU 元数据的 den.schema.host 共享接口，供 desktop 和 media 切面读取。
# 具体的 GPU 参数保留在各 host spec 中。
{lib, ...}: let
  inherit (lib) mkOption types;
in {
  den.schema.host = {
    options.gpu.vaapi = mkOption {
      type = types.nullOr (
        types.enum [
          "nvidia"
          "intel"
          "amd"
        ]
      );
      default = null;
      description = "VA-API driver family on this host (null when not declared).";
    };
  };
}
